import AVFoundation
import Foundation
import Observation
import BreathCore
import BreathLink

/// The wave game on the phone (the Game tab). It runs its own engine, so it needs no Mac: on the band's streams, the
/// same ones the Bridge forwards, or on a hold-to-breathe button for trying it without a band.
@MainActor @Observable
final class GameModel {
    enum Input: String, CaseIterable, Identifiable {
        case hold = "Hold to breathe"
        case band = "Band"
        var id: String { rawValue }
    }

    /// A countdown for the ring at the top.
    struct Countdown: Equatable {
        var label: String
        var seconds: Double
        var total: Double
        var fraction: Double { total > 0 ? min(1, max(0, seconds / total)) : 0 }
    }

    var input: Input = .band {
        didSet { if input != oldValue { restart() } }
    }
    /// One word per round is the target, and picks are scored. Practice never changes the saved vocabulary.
    var challenge = false {
        didSet { if challenge != oldValue { restart() } }
    }
    /// 8 words a round (3 breaths each) instead of 4 (2 breaths each).
    var eightWords = false {
        didSet { if eightWords != oldValue { restart() } }
    }
    /// The band starts from the phone's saved profile (last time's noise level) and updates it after a clean warm-up.
    /// Off by default; changing it starts the band's settle over.
    var useProfile = PhoneProfile.isEnabled {
        didSet {
            guard useProfile != oldValue else { return }
            PhoneProfile.isEnabled = useProfile
            restartBand()
        }
    }
    /// Cross-off (the default): a steady beat, and each beat you breathe or hold; options whose code doesn't match are
    /// crossed off until one is left. Scan: the words light up in turn and one breath picks the lit one. Both need only
    /// detection on the band. Pattern: breathe the word's line of short and long breaths.
    var select: SelectMode = .crossoff {
        didSet { if select != oldValue { restart() } }
    }
    /// Cross-off, EXPERIMENTAL: beats read inhale / exhale (guessed from heart rate) instead of breath / hold.
    var inhaleExhale = false {
        didSet { if inhaleExhale != oldValue { restart() } }
    }
    /// "Big breath at": the phone's calibration, or a fixed 5, 6 or 7σ.
    enum MinPeakChoice: Hashable {
        case calibrated
        case manual(Double)
    }
    /// The Game tab's menu picks it and it's remembered; the engine is remade, the settled pipeline is kept. Defaults to
    /// the calibration when one is saved, else 6σ.
    var minPeakChoice = GameModel.savedChoice() {
        didSet {
            guard minPeakChoice != oldValue else { return }
            switch minPeakChoice {
            case .calibrated: PhoneCalibration.choice = (true, nil)
            case .manual(let value): PhoneCalibration.choice = (false, value)
            }
            // A calibration run restarts the game when its sheet closes.
            if calibration == nil { restart() }
        }
    }
    /// The phone's saved big-breath calibration (σ), nil when uncalibrated.
    private(set) var calibratedMinPeak = PhoneCalibration.minPeak
    /// Cross-off on the band: only a breath whose peak reaches this many σ counts (as B, or as the start). The
    /// Conversation tab reads it too, so both use the same value.
    var minPeak: Double { Self.effectiveMinPeak(minPeakChoice, calibrated: calibratedMinPeak) }
    /// The σ the calibration was measured at, nil when unknown.
    private(set) var calibratedSigma = PhoneCalibration.sigma

    /// `minPeak` for a pipeline whose σ is `sigma`. A calibrated level is in the calibration pipeline's σ; another
    /// pipeline settles its own σ, and the same breath measures fewer σ where σ came out higher. Scaled, a big breath
    /// is the same size on every tab. A manual level, or an unknown σ, is used as it is.
    func minPeak(forSigma sigma: Double?) -> Double {
        guard minPeakChoice == .calibrated, let calibratedSigma, let sigma, sigma > 0 else { return minPeak }
        return minPeak * calibratedSigma / sigma
    }
    /// The big-breath calibration on screen (its sheet), nil otherwise. While it runs, band samples go to it, not the game.
    private(set) var calibration: CalibrationModel?
    /// The Conversation tab's reply cards, offered first in cross-off rounds (set by the Bridge; read only).
    @ObservationIgnored var suggestedReplies: () -> [String] = { [] }
    /// Buzzes the band when a word is picked (set by the Bridge, which holds the band).
    @ObservationIgnored var buzzBand: () -> Void = {}
    /// Lights and pulses the band once it has settled, to say "start" (set by the Bridge).
    @ObservationIgnored var cueBandStart: () -> Void = {}
    /// Sends a reply-round breath to the Mac, which passes it to the reply server (set by the Bridge).
    @ObservationIgnored var sendToMac: (BridgeMessage) -> Void = { _ in }

    // What the screen shows, copied from the engine after every event.
    private(set) var choices: [WaveChoice] = []
    private(set) var remaining: Set<Int> = []
    /// When each ruled-out line dropped out, so it can fade instead of going dim at once.
    private(set) var eliminatedAt: [Int: Date] = [:]
    /// Goes up with every new set of words on screen, so the ball can jump back to the start instead of gliding there.
    private(set) var roundSerial = 0
    private(set) var target: Int?
    private(set) var ball = WaveGame.Ball(segment: 0)
    private(set) var said: [String] = []
    private(set) var score = WaveGame.Score()
    private(set) var countdown: Countdown?
    private(set) var message = "Breathe the line of the word you want"
    /// The last breath counted at its peak and heart rate is still falling: the next breath should wait.
    private(set) var relaxing = false
    private(set) var heartRate: Double?
    /// How much to trust the last breath, 0…1 (`BreathConfidence`), on the band.
    private(set) var lastConfidence: Double?
    /// "Weak signal: adjust the band" while breaths are held back, or while settling waits for steady beats.
    private(set) var signalWarning: String?
    /// Seconds held so far, while the hold button is down.
    private(set) var held: Double?
    private(set) var bandSamples = 0
    /// Whether the Game tab is on screen (set by the Bridge on every tab change). One band feeds every tab, and only the
    /// one in front may act on it: off screen the band only keeps the game's pipeline settling.
    private(set) var isOnScreen = false
    /// When the band settled and the start was cued, so the screen can flash it too.
    private(set) var cuedAt: Date?
    /// The lines are replies from the reply server (Ryan's AI, through `breathtalk live`), not vocabulary words.
    private(set) var isReplyRound = false
    /// What the caregiver said, when the replies came from it.
    private(set) var replyTo: String?
    /// The reply the ball reached, waiting for a short breath to say it or a long one to cancel.
    private(set) var previewed: Int?
    /// No breath counts until one deep breath or Go: the game, each reply menu, and after any quiet spell.
    private(set) var waitingForStart = true
    /// While waiting for the start: how deep the breath now is, toward one that starts the game (0…1; nil while the
    /// band settles).
    private(set) var startDepth: Double?
    /// The band is still measuring its resting noise, so no breath can start the game yet.
    private(set) var settling = false
    /// The band started from the phone's saved profile, so its settle is the short one.
    private(set) var fromLastTime = false
    /// When the game (or reply round) last started, and whether a deep breath did it rather than Go.
    private(set) var startedAt: Date?
    private(set) var startedByBreath = false
    /// When a breath last came while waiting, not deep enough to start.
    private(set) var missedStartAt: Date?
    /// Scan mode, once started: the lit word (or 0 = Say it, 1 = Back while confirming a reply), and how far through
    /// its dwell it is (0…1).
    private(set) var lit: Int?
    private(set) var litFraction: Double?
    /// Scan mode: the word the breath forming now will pick, from the moment the band shows it rising until it counts
    /// or drops out (`BreathTalkEngine.scanReading`). Display only.
    private(set) var reading: Int?
    /// Scan mode: the ball reached a reply, and Say it / Back are lit in turn instead of the cards.
    private(set) var confirmScan = false
    /// Cross-off, once started: the code beat open now (from 0), how far through it (0…1), the beats a round needs,
    /// the beats judged so far, and whether the beat is holding for a breath that may be forming.
    private(set) var beat: Int?
    private(set) var beatFraction: Double?
    private(set) var beatCount = 2
    private(set) var beatInputs: [BeatSymbol] = []
    private(set) var beatHolding = false
    /// Cross-off: the beat a forming breath is being read for, and the options a B there would keep. Display only.
    private(set) var readingBeat: Int?
    private(set) var readingOptions: Set<Int> = []
    var isCrossOff: Bool { select == .crossoff }

    @ObservationIgnored private var engine: BreathTalkEngine
    /// The input the engine was made for.
    @ObservationIgnored private var engineInput = Input.band
    /// The band's pipeline, fed from the first sample whatever the input, so it settles in the background and a new game
    /// on the band starts settled. While the band is the input, the engine's own pipeline is the live one.
    @ObservationIgnored private var bandPipeline = BreathTalkEngine.makePipeline(config: GameModel.config(input: .band))
    @ObservationIgnored private var session = LiveSession()
    @ObservationIgnored private let clock = ContinuousClock()
    @ObservationIgnored private let started: ContinuousClock.Instant
    @ObservationIgnored private var heldSince: Double?
    @ObservationIgnored private let speech = AVSpeechSynthesizer()
    #if os(iOS)
    @ObservationIgnored private let speechSession = SpeechSession()
    #endif
    @ObservationIgnored private let store = JSONVocabularyStore(url: JSONVocabularyStore.defaultURL())
    /// A reply menu from the Mac, shown once no word is part-way.
    @ObservationIgnored private var waitingReply: ReplyState?
    /// The reply round's confirm rule: only a reply the server previewed can be said.
    @ObservationIgnored private var context: ContextSession?
    /// The breath last sent to the reply server, until its answer comes back.
    @ObservationIgnored private var sentBreath: (symbol: String, reliable: Bool)?
    /// Reply breaths waiting for the server's answer to the one before (a scan pick sends a card's whole code at once,
    /// and the server takes one breath at a time).
    @ObservationIgnored private var replyQueue: [Symbol] = []
    @ObservationIgnored private var lastBandSample: Double?
    /// Set while Go's own start is applied, so the screen says "Started" instead of praising a breath.
    @ObservationIgnored private var goPressed = false
    /// The band's warm-up has been checked for the phone's profile (once: there's one band pipeline per launch).
    @ObservationIgnored private var profileJudged = false

    init() {
        started = clock.now
        engine = Self.makeEngine(input: .band, challenge: false, eightWords: false, select: .crossoff, inhaleExhale: false,
                                 minPeak: Self.effectiveMinPeak(Self.savedChoice(), calibrated: PhoneCalibration.minPeak),
                                 store: store)
        // Band is the default: show the settle/start guidance before the first tick (same wording as restart()).
        message = startPrompt(input: .band, settling: engine.pipeline.detector.sigma == nil)

        #if os(iOS)
        speech.delegate = speechSession
        #endif
        refresh()
    }

    private var now: Double { (clock.now - started) / .seconds(1) }

    /// Seconds a breath can be held before it counts as long.
    var longFrom: Double { engine.config.timedClassifier.cutoff }
    /// Seconds a held breath takes to start the game.
    var startHoldSeconds: Double { engine.config.deepBreathHold }

    private static func config(input: Input) -> BreathTalkEngine.Config {
        var config = input == .hold ? BreathTalkEngine.Config.directInput : BreathTalkEngine.Config()
        config.mode = .game
        if input == .band {
            PhoneProfile.apply(to: &config)
            // The same detection that worked on the Mac CLI: the band already streams PPG to this tab.
            CrossOffOptions.applyPhoneBandDetection(to: &config)
        }
        return config
    }

    private static func makeEngine(input: Input, challenge: Bool, eightWords: Bool, select: SelectMode, inhaleExhale: Bool,
                                   minPeak: Double, store: JSONVocabularyStore, pipeline: BreathPipeline? = nil) -> BreathTalkEngine {
        var config = config(input: input)
        config.game = WaveGame.Config(breathsPerWord: eightWords ? 3 : 2, challenge: challenge,
                                      seed: UInt64(Date().timeIntervalSince1970))
        config.game.select = select
        config.game.inhaleExhale = inhaleExhale
        if select == .crossoff {
            config.gameTiming.beatSeconds = CrossOffOptions.phoneBeatSeconds
            config.perSecondHRGameTiming.beatSeconds = CrossOffOptions.phoneBeatSeconds
            config.crossOffMinPeak = minPeak
        }
        let vocabulary: VocabularyStore = challenge ? InMemoryVocabularyStore(store.load()) : store
        return BreathTalkEngine(config: config, composer: Composer(store: vocabulary), pipeline: pipeline)
    }

    private static func effectiveMinPeak(_ choice: MinPeakChoice, calibrated: Double?) -> Double {
        switch choice {
        case .calibrated: calibrated ?? CrossOffOptions.defaultMinPeak
        case .manual(let value): value
        }
    }

    /// The remembered "Big breath at" choice; calibrated only while a calibration is saved. Without one: calibrated if
    /// saved, else 6σ.
    private static func savedChoice() -> MinPeakChoice {
        let hasCalibration = PhoneCalibration.minPeak != nil
        switch PhoneCalibration.choice {
        case (true, _)? where hasCalibration: return .calibrated
        case (false, let value?)?: return .manual(value)
        default: return hasCalibration ? .calibrated : .manual(CrossOffOptions.defaultMinPeak)
        }
    }

    // MARK: Big-breath calibration

    /// Opens the calibration sheet on the band: the game stops taking band samples, and calibration carries on with the
    /// band's pipeline as it stands (settled or part-way), so a settled band doesn't settle again.
    func beginCalibration() {
        guard calibration == nil else { return }
        input = .band
        if engineInput == .band { bandPipeline = engine.pipeline }
        let model = CalibrationModel(config: Self.config(input: .band), pipeline: bandPipeline) { [weak self] in self?.now ?? 0 }
        model.onResult = { [weak self] result in
            guard let self, result.calibrated else { return }
            let sigma = calibration?.pipeline.detector.sigma
            PhoneCalibration.save(result.minPeak, sigma: sigma)
            calibratedMinPeak = result.minPeak
            calibratedSigma = sigma
            minPeakChoice = .calibrated
        }
        calibration = model
    }

    /// Closes the sheet (Done or Cancel; a good result was already saved) and restarts the game on the band pipeline as
    /// calibration left it, with the new effective minimum peak.
    func endCalibration() {
        guard let calibration else { return }
        bandPipeline = calibration.pipeline
        self.calibration = nil
        restart(keepingBand: false)
    }

    /// Deletes the saved calibration; a calibrated choice falls back to 6σ.
    func forgetCalibration() {
        PhoneCalibration.forget()
        calibratedMinPeak = nil
        if minPeakChoice == .calibrated { minPeakChoice = .manual(CrossOffOptions.defaultMinPeak) }
    }

    /// Deletes the phone's saved profile and starts the band's settle over from scratch.
    func forgetProfile() {
        PhoneProfile.forget()
        restartBand()
    }

    /// A new band pipeline, settling from the start with the current profile setting, and a fresh game on it.
    private func restartBand() {
        bandPipeline = BreathTalkEngine.makePipeline(config: Self.config(input: .band))
        profileJudged = false
        restart(keepingBand: false)
    }

    /// A fresh game with the current settings. On the band it keeps the detector, settled or part-way, unless
    /// `keepingBand` is false (a new `bandPipeline` was just made).
    func restart(keepingBand: Bool = true) {
        // Learn from the sentence in progress before it's dropped (a sentence said twice becomes a phrase).
        engine.composer.endSentence()
        // The reply server still holds any breaths of a reply round; a new game can't pick up where it stood.
        waitingReply = nil
        context = nil
        sentBreath = nil
        replyQueue = []
        if keepingBand && engineInput == .band { bandPipeline = engine.pipeline }
        engine = Self.makeEngine(input: input, challenge: challenge, eightWords: eightWords, select: select,
                                 inhaleExhale: inhaleExhale, minPeak: minPeak, store: store,
                                 pipeline: input == .band ? bandPipeline : nil)
        engineInput = input
        heldSince = nil
        cuedAt = nil
        startedAt = nil
        missedStartAt = nil
        message = startPrompt(input: input, settling: engine.pipeline.detector.sigma == nil)
        handle(.tick(now))
    }

    /// Ticks the game's timers while the tab is on screen.
    func run() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
            // The game is parked while calibration has the band (the sheet ticks its own engine).
            if calibration == nil { handle(.tick(now)) }
        }
    }

    /// A band sample (main queue), the same message the Bridge forwards to the Mac. While calibrating it goes to
    /// the calibration instead of the game. Off the band input, or off screen, it only warms up the band's pipeline.
    func band(_ message: BridgeMessage) {
        bandSamples += 1
        lastBandSample = now
        for event in session.receive(message, at: now) {
            if let calibration {
                calibration.band(event)
            } else if engineInput == .band, isOnScreen {
                handle(event)
            } else if case .sample(let sample) = event {
                if engineInput == .band { engine.settle(sample) } else { _ = bandPipeline.ingest(sample) }
            }
        }
    }

    /// The Game tab came on screen or went away. Going away, the word or reply round in progress is dropped and the
    /// game waits for its start again: nothing the band reads in the background is picked or said, and beats that ran
    /// out while away can't pick anything on return. The sentence so far stays.
    func setOnScreen(_ onScreen: Bool) {
        guard onScreen != isOnScreen else { return }
        isOnScreen = onScreen
        guard !onScreen else {
            refresh()
            return
        }
        cancelPress()
        waitingReply = nil
        if engine.game.replyMenu != nil { endReplies(engine.resolveReply(.ended)) }
        if !engine.pause().isEmpty { message = "Paused while away: press Go, or one big breath, to start" }
        refresh()
    }

    /// The Go button: starts the game, or the reply round on screen, without a deep breath.
    func go() {
        goPressed = true
        defer { goPressed = false }
        apply(engine.start())
        dealWaitingReply()
    }

    /// Cross-off: takes back the last beat; the options it crossed off come back.
    func undoBeat() { apply(engine.undoBeat()) }

    /// Cross-off: clears this round's beats and starts them over.
    func resetRound() {
        let out = engine.resetCrossOff()
        apply(out)
        if !out.isEmpty { message = "Round cleared: breathe or hold on each beat" }
    }

    /// The next page of words (cross-off: the rest of the fixed list).
    func nextWords() { apply(engine.nextPage()) }

    func pressBegan() {
        guard input == .hold, heldSince == nil else { return }
        heldSince = now
        handle(.activity(true, at: now))
    }

    func pressEnded() {
        guard let start = heldSince else { return }
        heldSince = nil
        handle(.breath(.direct(start: start, end: max(now, start + 0.05))))
    }

    /// The press was taken away (a tab switch, Control Center, a call): drop the inhale instead of counting it.
    func cancelPress() {
        guard heldSince != nil else { return }
        heldSince = nil
        message = "Breath cancelled"
        handle(.activity(false, at: now))
    }

    // MARK: Replies

    /// The reply server's state, relayed by the Mac: a new menu, the answer to a breath, or the menu closing.
    func reply(_ state: ReplyState) {
        guard !challenge, let id = state.menu_id else { return }
        if engine.game.replyMenu == id, var session = context {
            let sent = sentBreath ?? ("", false)
            if !Self.pollEvents.contains(state.event) { sentBreath = nil }
            let outcome = session.receive(state, symbol: sent.symbol, reliable: sent.reliable)
            context = session
            switch outcome {
            case .speak(let text):
                let said = engine.resolveReply(.confirmed(text))
                endReplies(said.isEmpty ? engine.resolveReply(.ended) : said)
            case .end:
                endReplies(engine.resolveReply(.ended))
                message = "Replies closed"
            case .preview(let text):
                // The server and the ball must agree on the reply, or nothing can be said.
                if previewedText != text {
                    endReplies(engine.resolveReply(.ended))
                    message = "Replies closed (the Mac read the breaths differently)"
                }
            case .pending:
                guard Self.restartEvents.contains(state.event) else { break }
                replyQueue = []
                apply(engine.resolveReply(.restart))
                message = Self.restartMessage(state.event)
            }
            // The next breath of a scan pick, once the server has answered the one before.
            if sentBreath == nil, !replyQueue.isEmpty, engine.game.replyMenu == id { sendReplyBreath(replyQueue.removeFirst()) }
        } else if engine.game.replyMenu == nil, ContextSession(state: state) != nil {
            waitingReply = state
            handle(.tick(now))
        } else if waitingReply?.menu_id == id, !state.isOpen {
            waitingReply = nil
        }
    }

    /// The Mac went away, and the reply server with it: the reply round can't be confirmed.
    func linkLost() {
        waitingReply = nil
        guard engine.game.replyMenu != nil else { return }
        endReplies(engine.resolveReply(.ended))
        message = "Lost the Mac: back to words"
    }

    /// States the Mac sends when it polls, not in answer to a breath.
    private static let pollEvents: Set<String> = ["state", "selection_expired", "menu_expired"]
    /// The server dropped the breaths so far; the ball goes back to the start of the same replies.
    private static let restartEvents: Set<String> = ["selection_expired", "rejected", "uncertain_input", "poor_signal",
                                                     "unassigned_code"]

    private static func restartMessage(_ event: String) -> String {
        switch event {
        case "rejected": "Cancelled: pick a reply again"
        case "uncertain_input": "Unsure breath: go clearly short or long, from the start"
        case "poor_signal": "Weak band signal: start the reply again"
        case "selection_expired": "Too long between breaths: start the reply again"
        default: "Start the reply again"
        }
    }

    private var previewedText: String? { engine.game.previewed.map { engine.game.choices[$0].text } }

    private func endReplies(_ outputs: [EngineOutput]) {
        context = nil
        sentBreath = nil
        replyQueue = []
        apply(outputs)
    }

    /// A waiting reply menu becomes the round once no word is part-way and no breath is forming.
    private func dealWaitingReply() {
        guard let state = waitingReply, engine.game.breaths.isEmpty, engine.game.replyMenu == nil, !engine.isPending,
              !engine.isSettling else { return }
        let outputs = engine.dealReplies(state)
        waitingReply = nil
        guard !outputs.isEmpty else { return }
        context = ContextSession(state: state)
        sentBreath = nil
        apply(outputs)
    }

    /// Passes a reply-round breath to the Mac, for the reply server.
    private func sendReplyBreath(_ symbol: Symbol) {
        guard let id = engine.game.replyMenu else { return }
        // The band has to be streaming for its breaths to be trusted; the hold button always is.
        let signalOK = input == .hold || lastBandSample.map { now - $0 < 3 } == true
        let kind = String(symbol.kind.rawValue)
        sentBreath = (kind, !symbol.uncertain && signalOK)
        sendToMac(.replySymbol(menuID: id, eventID: UUID().uuidString, symbol: kind, uncertain: symbol.uncertain,
                               signalOK: signalOK))
    }

    // MARK: Engine

    private func handle(_ event: SourceEvent) {
        if select == .crossoff { engine.suggestedOptions = suggestedReplies() }
        apply(engine.handle(event))
        dealWaitingReply()
    }

    private func apply(_ outputs: [EngineOutput]) {
        for output in outputs {
            switch output {
            case .effect(.speak(let text)): speak(text)
            case .effect(.buzz): buzzBand()
            case .effect(.cueStart):
                cueBandStart()
                cuedAt = Date()
                message = engine.game.started ? "Go: breathe the line of the word you want"
                    : "Band ready: press Go, or take one long deep breath, to start"
            case .game(let event):
                switch event {
                case .round:
                    roundSerial += 1
                    eliminatedAt = [:]
                case .step(let symbol, _) where engine.game.replyMenu != nil:
                    if sentBreath == nil { sendReplyBreath(symbol) } else { replyQueue.append(symbol) }
                case .replyBreath(let symbol):
                    // One answer to the preview: later breaths wait for it.
                    if sentBreath == nil { sendReplyBreath(symbol) }
                case .started:
                    startedAt = Date()
                    startedByBreath = !goPressed
                    missedStartAt = nil
                case .notStarted:
                    missedStartAt = Date()
                default:
                    break
                }
                if let text = (select == .scan ? Self.describeScan(event, replyRound: engine.game.replyMenu != nil,
                                                                   settling: engine.isSettling)
                               : select == .crossoff ? describeCrossOff(event) : nil)
                    ?? Self.describe(event, replyRound: engine.game.replyMenu != nil, started: engine.game.started,
                                     settling: engine.isSettling) { message = text }
            case .signalChanged(let signal): message = "Reading breaths from \(signal.rawValue)"
            case .undo(let result):
                message = result == .nothing ? "Nothing to undo" : result.text.replacingOccurrences(of: "undo: ", with: "Undone: ")
            case .signal(let notice):
                if notice != .heldBreath { message = notice.text.prefix(1).uppercased() + notice.text.dropFirst() }
            case .symbol(_, let breath):
                if breath.origin == .detected { lastConfidence = breath.confidence }
            case .decoded: break
            }
        }
        refresh()
    }

    private func refresh() {
        let game = engine.game
        choices = game.choices
        let live = Set(game.remaining)
        if live != remaining {
            let now = Date()
            for index in remaining.subtracting(live) { eliminatedAt[index] = now }
            // The ball went back to the start: its lines are live again.
            for index in live { eliminatedAt[index] = nil }
            remaining = live
        }
        target = game.target
        isReplyRound = game.replyMenu != nil
        replyTo = game.replyTranscript
        previewed = game.previewed
        waitingForStart = !game.started
        startDepth = engine.startDepth
        settling = engine.isSettling
        signalWarning = engine.signalWarning
        ball = engine.ball
        said = engine.composer.sentence
        score = game.score
        heartRate = engine.pipeline.heartRate
        held = heldSince.map { now - $0 }
        relaxing = engine.isRelaxing
        lit = game.scanLit
        litFraction = game.scanFraction(now: engine.now)
        confirmScan = game.isConfirmScan
        let detector = engine.pipeline.detector
        fromLastTime = (engineInput == .band ? engine.pipeline : bandPipeline).detector.config.prior != nil
        if !profileJudged { profileJudged = PhoneProfile.update(from: engineInput == .band ? engine.pipeline : bandPipeline) }
        // While the band is still settling, the ring stays on the settle countdown, even after Go: beats
        // are parked until a baseline exists, so they don't all score as holds.
        if engine.isSettling {
            let total = detector.effectiveSettleSeconds
            countdown = Countdown(label: fromLastTime ? "from last time" : "settling", seconds: total * (1 - detector.settleProgress), total: total)
        } else if let left = game.beatRemaining(now: engine.now) {
            let label = game.beats?.clock.heldAt != nil ? "holding" : "beat \(min((game.currentBeat ?? 0) + 1, beatCount))/\(beatCount)"
            countdown = Countdown(label: label, seconds: left, total: game.timing.beatSeconds)
        } else if let left = game.scanStepRemaining(now: engine.now) {
            countdown = Countdown(label: engine.isPending ? "holding" : "next", seconds: left, total: game.timing.scanDwell)
        } else if let left = game.stepRemaining(now: engine.now) {
            countdown = Countdown(label: "next breath", seconds: left, total: game.timing.stepTimeout)
        } else if let left = game.refreshRemaining(now: engine.now) {
            countdown = Countdown(label: "new words", seconds: left, total: game.timing.refreshAfter)
        } else {
            countdown = nil
        }
        reading = engine.scanReading
        let round = game.crossOff
        beat = game.currentBeat
        beatFraction = game.beatFraction(now: engine.now)
        beatCount = round?.needed ?? game.choices.first?.pattern.count ?? (eightWords ? 3 : 2)
        beatInputs = round?.input ?? []
        beatHolding = round?.clock.heldAt != nil
        readingBeat = engine.crossOffReadingBeat
        readingOptions = engine.crossOffReading ?? []
    }

    /// Start wording: on the band in cross-off, a big breath (the min-peak filter) starts the game, short or long.
    private func startPrompt(input: Input, settling: Bool) -> String {
        switch input {
        case .hold:
            return "Press Go, or hold one long breath (4 s), to start"
        case .band:
            let breath = select == .crossoff ? "one big breath" : "one long deep breath"
            return settling
                ? "Band settling in the background: press Go, or \(breath) once it's done"
                : "Press Go, or take \(breath), to start"
        }
    }

    private static func describe(_ event: GameEvent, replyRound: Bool, started: Bool, settling: Bool) -> String? {
        switch event {
        case .round(_, let page, _):
            if replyRound { return "Replies: press Go, or one long deep breath, to start" }
            if !started { return settling ? nil : "Press Go, or take one long deep breath, to start" }
            return page > 0 ? "New words" : nil
        case .step(let symbol, let remaining):
            let kind = symbol.kind == .dot ? "Short breath" : "Long breath"
            return kind + (symbol.uncertain ? " (unsure)" : "") + " · \(remaining.count) left"
        case .picked(let choice, let hit):
            return "“\(choice.text)”" + (hit == true ? "  ✓ target" : hit == false ? "  ✗ not the target" : "")
        case .reset:
            return "No next breath: back to the start"
        case .idle:
            return "Sentence over: press Go, or one long deep breath, for the next"
        case .preview(let choice):
            return "“\(choice.text)”: short breath says it, long breath cancels"
        case .replyBreath:
            return "Checking with the Mac…"
        case .started:
            if settling { return "Started: breaths count once the band settles" }
            return replyRound ? "Started: breathe the line of your reply" : "Started: breathe the line of the word you want"
        case .notStarted:
            return "Not started: press Go, or take one long deep breath"
        case .stopped:
            return "No breaths for a while: press Go, or one long deep breath, to start"
        }
    }

    /// Cross-off's wording, where it differs from breathing lines.
    private func describeCrossOff(_ event: GameEvent) -> String? {
        let game = engine.game
        switch event {
        case .started where !engine.isSettling:
            return inhaleExhale ? "Started: each beat, breathe in (I) or out (E)" : "Started: each beat, breathe (B) or hold (H)"
        case .notStarted:
            return "Not started: press Go, or take one big breath"
        case .stopped:
            return "No breaths for a while: press Go, or one big breath, to start"
        case .round(_, _, _) where !game.started && !engine.isSettling:
            return "Press Go, or take one big breath, to start"
        case .step:
            guard let verdict = game.verdicts.last else { return nil }
            let crossed = verdict.crossedOff.isEmpty ? "" : " · crossed off \(verdict.crossedOff.joined(separator: ", "))"
            return "Beat \(verdict.beat + 1): \(Self.beatName(verdict.symbol))\(crossed)"
        case .picked(let choice, let hit) where !game.started && game.replyMenu == nil:
            return "“\(choice.text)”" + (hit == true ? "  ✓ target" : hit == false ? "  ✗ not the target" : "")
                + " · all holds: press Go or one deep breath for the next"
        case .preview(let choice):
            return "“\(choice.text)”: breathe on the next beat to say it, hold to go back"
        case .reset:
            return "Back to the first beat"
        case .round(_, let page, _) where page > 0 && game.started:
            return "New words: breathe or hold on each beat"
        default:
            return nil
        }
    }

    static func beatName(_ symbol: BeatSymbol) -> String {
        switch symbol {
        case .breath: "breath"
        case .hold: "hold"
        case .inhale: "inhale"
        case .exhale: "exhale"
        case .neutral: "unclear, beat repeats"
        }
    }

    /// Scan mode's wording, where it differs from breathing lines.
    private static func describeScan(_ event: GameEvent, replyRound: Bool, settling: Bool) -> String? {
        switch event {
        case .started where !settling:
            return replyRound ? "Started: breathe once when your reply lights up" : "Started: breathe once when your word lights up"
        case .round(_, let page, _) where page > 0:
            return "New words: breathe once when yours lights up"
        case .step:
            return "Picked by breath"
        case .preview(let choice):
            return "“\(choice.text)”: breathe on Say it, or on Back"
        default:
            return nil
        }
    }

    private func speak(_ text: String) {
        // Only the tab on screen speaks.
        guard isOnScreen else { return }
        #if os(iOS)
        // Playback, so the ring/silent switch doesn't mute the voice.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        speech.speak(AVSpeechUtterance(string: text))
    }
}

#if os(iOS)
/// Lets other apps' audio come back up once the voice has finished.
private final class SpeechSession: NSObject, AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { release(synthesizer) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { release(synthesizer) }

    private func release(_ synthesizer: AVSpeechSynthesizer) {
        guard !synthesizer.isSpeaking else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
#endif
