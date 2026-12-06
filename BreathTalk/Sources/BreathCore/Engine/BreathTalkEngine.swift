import Foundation

/// What the engine reports for each source event, in order.
public enum EngineOutput: Sendable, Equatable {
    case symbol(Symbol, BreathEvent)
    case decoded(DecoderOutput)
    /// The wave game moved on (game mode only).
    case game(GameEvent)
    case effect(Effect)
    /// The detector switched to a different heart-rate source.
    case signalChanged(HeartSignal)
    /// The signal checks changed their mind: steady beats, a noisy settle, a weak signal (`SignalWatch`).
    case signal(SignalNotice)
    /// A very long, deep breath took back the last letter, word or pick (`UndoGesture`). It isn't a dash.
    case undo(UndoResult)
}

/// The whole speaking model: samples or breaths in, dots and dashes, letters, words and speech out.
/// The same engine runs on synthetic heartbeats, replays, the spacebar, and (phase 2) the live band.
///
/// Two modes share the detection: Morse spells letter by letter; the wave game picks whole words, each a short pattern
/// of short and long breaths.
public final class BreathTalkEngine {
    public enum Mode: Sendable, Equatable {
        /// Dots and dashes spell letters, then words (`MorseDecoder` + `Composer`).
        case morse
        /// Each round offers a few words, each on its own line of breaths (`WaveGame`).
        case game
    }

    public struct Config: Sendable {
        public var mode = Mode.morse
        public var detector = BreathEventDetector.Config()
        public var cleaner = BBICleaner.Config()
        /// Which heart-rate source feeds the detector.
        public var signal = SignalMode.auto
        public var decoder = MorseDecoder.Config.heartRate
        /// Letter and word gaps while the band's once-a-second heart rate is the source.
        public var perSecondHRDecoder = MorseDecoder.Config.perSecondHeartRate
        /// Choices per round and challenge mode, for the wave game.
        public var game = WaveGame.Config()
        public var gameTiming = WaveGame.Timing.heartRate
        /// The wave game's timers while the band's once-a-second heart rate is the source.
        public var perSecondHRGameTiming = WaveGame.Timing.perSecondHeartRate
        /// For breaths found in heart rate.
        public var heartRateClassifier = SymbolClassifier.heartRate
        /// For breaths found in the band's once-a-second heart rate, which the band smooths, so its breaths measure
        /// longer. Tuned with `breathtalk sweep --signal hr`.
        public var perSecondHRClassifier = SymbolClassifier.perSecondHeartRate
        /// For breaths timed directly (spacebar).
        public var timedClassifier = SymbolClassifier.timedInhale
        /// The game, and each reply round, starts with a deep breath (or Go): a long one whose heart-rate rise reaches
        /// this many times the detection threshold. On the band recording of 2026-12-05 ordinary breaths reached 2.9×
        /// (short) and 2.8× (long), so at 2× they kept starting the game by themselves.
        public var deepBreathFactor = 3.0
        /// The same for a timed breath (hold button, spacebar): held at least this long, in seconds.
        public var deepBreathHold = 4.0
        /// Cross-off on the band: only a breath whose peak reaches this many σ counts (as B, or as the start); a smaller
        /// one is left out, so normal breathing reads as a hold. Nil counts every detected breath. Timed breaths
        /// (hold button, keys) ignore it. On the PPG recording of 2026-12-06 normal breaths peaked at 1–5σ, deliberate
        /// big ones at 6–14σ.
        public var crossOffMinPeak: Double?
        /// The noise level (σ, bpm) the minimum peak is measured against never counts above this. A warm-up taken
        /// while breathing or on a loose band froze σ at 16 bpm on 2026-12-06 (the other runs: 5–8), which put 6σ
        /// beyond any breath, so every breath read as small and nothing counted.
        public var crossOffSigmaCap = 8.0
        /// The game's ball runs this many seconds ahead of the shown trace while heart rate climbs (its rise rate
        /// times this), so it lifts as a breath starts instead of once the rise gets high. 0 draws the level alone.
        public var ballLeadSeconds = BreathTalkEngine.ballLead
        /// The start gate and the weak-signal hold.
        public var watch = SignalWatch.Config()
        /// The undo breath; nil turns it off (accuracy runs, `--no-undo`).
        public var undo: UndoGesture? = .default
        /// A started scan game reports each breath sooner after its peak (`confirmsScanEarly`).
        public var scanEarlyConfirm = true
        /// The fused breath signal (`--signal fused`, `RespiratoryFusion`): heart rate plus PPG pulse size, baseline and
        /// beat rate, weighted by how well each is tracking. Nil (the default) feeds the detector heart rate alone.
        public var fusion: RespiratoryFusion.Config?

        public init() {}

        /// For sources that time each inhale themselves (spacebar): no detection lag, so shorter gaps.
        public static var directInput: Config {
            var config = Config()
            config.decoder = .direct
            config.gameTiming = .direct
            return config
        }
    }

    public let config: Config
    public private(set) var pipeline: BreathPipeline
    public private(set) var decoder: MorseDecoder
    public internal(set) var game: WaveGame
    public let composer: Composer
    /// Latest time seen on the source's clock.
    public private(set) var now = 0.0
    /// When the current direct inhale started (key held), if one is in progress.
    public private(set) var inhaleStartedAt: Double?
    /// Cross-off: suggested replies (the phone's Conversation cards) to offer before the fixed list, read at each deal.
    public var suggestedOptions: [String] = []
    /// Cross-off: offer only `suggestedOptions`, not the fixed list after them (reply cards: nothing but the replies).
    public var suggestedOnly = false

    /// `pipeline` carries on one already running (made by `makePipeline` with the same config), so a new game on the
    /// same band doesn't settle again.
    public init(config: Config = Config(), composer: Composer = Composer(), pipeline: BreathPipeline? = nil) {
        self.config = config
        self.composer = composer
        self.pipeline = pipeline ?? Self.makePipeline(config: config)
        let perSecond = config.signal == .fixed(.hr) || self.pipeline.activeSignal == .hr
        decoder = MorseDecoder(config: perSecond ? config.perSecondHRDecoder : config.decoder)
        game = WaveGame(config: config.game, timing: perSecond ? config.perSecondHRGameTiming : config.gameTiming)
    }

    /// The pipeline an engine with `config` starts with: band samples can warm it up before the engine exists.
    public static func makePipeline(config: Config) -> BreathPipeline {
        // The game counts each breath at its peak, a few seconds sooner. Morse waits for the trace to fall: its letter
        // gap counts from the breath's end, and "ready" waits for the trace either way, so an earlier end would cut
        // into the time to start the next breath of a letter. Width needs the whole breath, so a width classifier
        // (`--feature width`) keeps the game waiting too.
        var detector = config.detector
        let usesWidth = config.heartRateClassifier.feature == .width || config.perSecondHRClassifier.feature == .width
        if config.mode == .game, !usesWidth { detector.reportAtPeak = true }
        return BreathPipeline(detector: detector, cleaner: config.cleaner, signal: config.signal, watch: config.watch,
                              fusion: config.fusion)
    }

    /// Calibration on a pipeline that is still settling: skip the start gate and aim to finish in about 20 s.
    public func prepareShortCalibrationSettle(seconds: Double = 20) {
        pipeline.prepareShortCalibrationSettle(seconds: seconds)
    }

    /// Adopts the best σ already in hand so calibration can leave the settle instead of hanging.
    public func acceptBestSettle() -> Bool { pipeline.acceptBestSigma() }

    public var isPending: Bool { pipeline.isPending || inhaleStartedAt != nil }

    /// The contextual demo uses classified symbols without feeding Morse.
    /// Word Waves is a separate engine mode and never enters this routing path.
    public private(set) var morseEnabled = true
    private(set) var morseNotBefore: Double?
    public var canSwitchMode: Bool {
        config.mode == .morse && !isPending && !isSettling && decoder.symbols.isEmpty
            && decoder.wordGapRemaining(now: now, holdForPhrase: composer.phraseCandidate != nil) == nil
            && composer.currentWord.isEmpty
    }

    @discardableResult
    public func setMorseRouting(_ enabled: Bool, notBefore: Double? = nil) -> Bool {
        guard config.mode == .morse else { return false }
        guard enabled != morseEnabled else { return true }
        guard !isPending, enabled || canSwitchMode else { return false }
        if !enabled { _ = composer.handle(.idle) }
        decoder = MorseDecoder(config: decoder.config)
        morseNotBefore = enabled ? notBefore : nil
        morseEnabled = enabled
        return true
    }

    /// The phrase shortcut waiting for its pause (Morse only): what will be spoken, when, and how long a new breath may
    /// still start and keep spelling instead. Nil while a breath is forming: the phrase waits for it, so a countdown
    /// would run to 0 and say "stay still" just as the user breathes to keep spelling.
    public struct PhraseCountdown: Sendable, Equatable {
        public var entry: VocabEntry
        /// Seconds of stillness left before the phrase is spoken.
        public var speaksIn: Double
        /// Seconds left to start a breath that shows up before the phrase is spoken (detection lag taken off).
        public var startBreathWithin: Double
    }

    public var phraseCountdown: PhraseCountdown? {
        guard config.mode == .morse, morseEnabled, !isPending, decoder.symbols.isEmpty, let entry = composer.phraseCandidate,
              let remaining = decoder.wordGapRemaining(now: now, holdForPhrase: true) else { return nil }
        return PhraseCountdown(entry: entry, speaksIn: remaining, startBreathWithin: max(0, remaining - decoder.config.breathLag))
    }

    /// True while heart rate falls back after a breath that already counted (game mode): still pending, so the timers
    /// wait, but the next breath should wait too, or it lands on this one's tail.
    public var isRelaxing: Bool { inhaleStartedAt == nil && pipeline.detector.isRelaxing }

    /// True while the detector is still measuring the resting noise level, so no breath can be found yet.
    public var isSettling: Bool { pipeline.sawSamples && pipeline.detector.sigma == nil }

    /// True while the signal is too weak to read: breaths are held back until beats come steadily again.
    public var isHolding: Bool { pipeline.watch.isHolding }

    /// Where the wave game's ball is: the breaths counted in this word, and the breath forming now.
    public var ball: WaveGame.Ball {
        let detector = pipeline.detector
        if let held = inhaleStartedAt {
            let leaning = config.timedClassifier.classify(.direct(start: held, end: now)).kind
            return WaveGame.Ball(segment: game.breaths.count, forming: now - held, height: 1, leaning: leaning)
        }
        // Signed, so the ball sinks under the lane as heart rate falls on the exhale instead of parking on it.
        let threshold = detector.thresholdHigh ?? detector.config.minThresholdBpm
        let lead = config.ballLeadSeconds * max(0, traceSlope ?? 0)
        let height = Self.ballHeight(((traceShown ?? 0) + lead) / threshold)
        // The breath forming runs on the shown trace's clock too, so the ball slides along the hill as it starts to rise,
        // not `traceDelay` before.
        let shownNow = now - Self.traceDelay
        let forming = detector.pendingSince.flatMap { shownNow >= $0 ? shownNow - $0 : nil }
        return WaveGame.Ball(segment: game.breaths.count, forming: forming, height: height)
    }

    /// While the game waits for its start: how far the breath now is toward a deep one (0…1), for the start guide. Held
    /// time against `deepBreathHold` on timed input; on the band, the shown trace against `deepBreathFactor` thresholds
    /// (the band also needs the breath to be long, so a full bar is "deep enough", not yet "started"). 0 with no breath
    /// and no samples; nil once started, and on the band until it settles.
    public var startDepth: Double? {
        guard config.mode == .game, !game.started else { return nil }
        if let held = inhaleStartedAt { return min(1, (now - held) / config.deepBreathHold) }
        guard pipeline.sawSamples else { return 0 }
        guard !isSettling, let threshold = pipeline.detector.uncappedThresholdHigh else { return nil }
        return min(1, max(0, (traceShown ?? 0) / (config.deepBreathFactor * threshold)))
    }

    /// How far the ball's height reaches, in breath thresholds: up past one for a deep breath, down for the exhale.
    static let ballRange = -0.8...1.2

    /// The trace in thresholds, eased into `ballRange`: one for one near rest, flattening toward the ends. On the band
    /// of 2026-12-05 the trace swung ±6–10 bpm against a 4 bpm threshold, and a hard clamp held the ball stuck at
    /// the top or bottom over half the time. Eased, it still moves as the breath turns.
    static func ballHeight(_ level: Double) -> Double {
        let end = level >= 0 ? ballRange.upperBound : -ballRange.lowerBound
        return end * tanh(level / end)
    }

    /// The trace as it was `traceDelay` seconds ago, interpolated between its points, or its newest point if that's older.
    /// The trace grows a beat at a time, so its newest point would move the ball once a beat, and carrying that point on
    /// along its slope overshoots at every turn.
    var traceShown: Double? {
        let trace = pipeline.detector.trace
        let time = now - Self.traceDelay
        guard let i = trace.lastIndex(where: { $0.time <= time }) else { return trace.first?.value }
        guard i + 1 < trace.count else { return trace[i].value }
        let a = trace[i], b = trace[i + 1]
        return a.value + (b.value - a.value) * (time - a.time) / (b.time - a.time)
    }

    /// How fast the shown trace climbs or falls, in bpm per second: a least-squares line through its points over the
    /// `slopeWindow` before the shown time, the shown point included. Only points that have arrived, nothing past the
    /// newest. Nil with too few points to fit.
    private var traceSlope: Double? {
        let trace = pipeline.detector.trace
        let end = now - Self.traceDelay
        guard let shown = traceShown else { return nil }
        var points = trace.filter { $0.time > end - Self.slopeWindow && $0.time < end }.map { ($0.time, $0.value) }
        if let last = trace.last, last.time >= end { points.append((end, shown)) }
        guard points.count >= 3 else { return nil }
        let meanT = points.map(\.0).reduce(0, +) / Double(points.count)
        let meanV = points.map(\.1).reduce(0, +) / Double(points.count)
        let spread = points.map { ($0.0 - meanT) * ($0.0 - meanT) }.reduce(0, +)
        guard spread > 0 else { return nil }
        return points.map { ($0.0 - meanT) * ($0.1 - meanV) }.reduce(0, +) / spread
    }

    /// The ball's lead while heart rate climbs (`Config.ballLeadSeconds`). TUNE: set from the replay below.
    public static let ballLead = 0.0

    /// The span `traceSlope` fits over.
    private static let slopeWindow = 1.0

    /// On the band recordings of 2026-12-05 the newest beat was already 1–1.5 s old (median) when it landed. A little
    /// further back, points have nearly always arrived: there the 99th-percentile step between 50 ms ticks fell 6–15×
    /// against the newest point, for about half a second more lag. 2 s gained little more.
    static let traceDelay = 1.75

    public func handle(_ event: SourceEvent) -> [EngineOutput] {
        var out: [EngineOutput] = []
        if config.mode == .game, !game.isDealt {
            now = max(now, Playback.time(of: event))
            out += deal()
        }
        switch event {
        case .sample(let sample):
            let (breaths, outputs) = ingest(sample)
            out += outputs
            for breath in breaths { out += accept(breath) }
        case .breath(let breath):
            now = max(now, breath.end)
            // A timed breath ends the inhale itself; clearing it first would let a gap fire before the breath counts.
            if breath.origin == .direct { inhaleStartedAt = nil }
            out += accept(breath)
        case .activity(let active, let time):
            now = max(now, time)
            inhaleStartedAt = active ? time : nil
        case .tick(let time):
            now = max(now, time)
            if pipeline.sawSamples {
                pipeline.observe(now: now)
                out += pipeline.takeNotices().map(EngineOutput.signal)
            }
        }
        out += advance()
        return out
    }

    /// A band sample for a screen that isn't showing: the pipeline keeps settling (and follows a signal change), so
    /// it is ready when the screen comes back, but nothing it detects is acted on: no beat, no start, no pick, no
    /// speech.
    public func settle(_ sample: SensorSample) {
        _ = ingest(sample)
    }

    /// The screen went away: the word or round in progress is dropped and the game waits for its own start again, as
    /// after the idle rule, so beats that run out while nobody is looking can't pick anything. The sentence stays.
    public func pause() -> [EngineOutput] {
        inhaleStartedAt = nil
        guard config.mode == .game, game.stop(now: now) else { return [] }
        return [.game(.stopped)]
    }

    /// Feeds one sample to the pipeline: the breaths it found, and what changed (a signal switch, notices, the end of
    /// settling), for `handle` to act on.
    private func ingest(_ sample: SensorSample) -> (breaths: [BreathEvent], outputs: [EngineOutput]) {
        var out: [EngineOutput] = []
        now = max(now, sample.time)
        let source = pipeline.activeSignal
        let wasSettling = pipeline.detector.sigma == nil
        pipeline.setEarlyConfirm(confirmsScanEarly)
        pipeline.setLateConfirm(crossOffLateConfirmBpm)
        let breaths = pipeline.ingest(sample)
        if let active = pipeline.activeSignal, active != source {
            decoder.config = active == .hr ? config.perSecondHRDecoder : config.decoder
            game.timing = active == .hr ? config.perSecondHRGameTiming : config.gameTiming
            out.append(.signalChanged(active))
        }
        pipeline.observe(now: now)
        out += pipeline.takeNotices().map(EngineOutput.signal)
        if wasSettling, pipeline.detector.sigma != nil { out.append(.effect(.cueStart)) }
        return (breaths, out)
    }

    private func accept(_ breath: BreathEvent) -> [EngineOutput] {
        let classifier = breath.origin == .direct ? config.timedClassifier
            : pipeline.activeSignal == .hr ? config.perSecondHRClassifier : config.heartRateClassifier
        let symbol = classifier.classify(breath)
        if let undone = undo(symbol, breath) { return undone }
        if let crossed = crossOffAccept(symbol, breath) { return crossed }
        if isCrossOff, breath.origin == .detected, let min = config.crossOffMinPeak {
            let measured = breath.peak * crossOffPeakScale
            if measured < min { return [.signal(.smallBreath(peak: measured, min: min))] }
        }
        switch config.mode {
        case .morse:
            if morseEnabled, morseNotBefore.map({ breath.start >= $0 }) ?? true {
                decoder.receive(symbol, at: breath.end)
            }
            return [.symbol(symbol, breath)]
        case .game:
            return [.symbol(symbol, breath)] + play(game.receive(symbol, at: breath.end, deep: isDeep(breath, symbol), startedAt: breath.start))
        }
    }

    /// Long, and clearly bigger than a breath that just counts: the start of the game or a reply round. A short breath
    /// never is, however high its rise: short ones reached 3.9× on the band.
    private func isDeep(_ breath: BreathEvent, _ symbol: Symbol) -> Bool {
        if breath.origin == .direct { return breath.end - breath.start >= config.deepBreathHold }
        // Cross-off with a minimum peak: a breath that got this far passed it, and a big breath starts the game, long or not.
        if isCrossOff, config.crossOffMinPeak != nil { return true }
        // Uncapped: the threshold cap makes breaths easier to count, not the start.
        guard symbol.kind == .dash, let sigma = pipeline.detector.sigma, let threshold = pipeline.detector.uncappedThresholdHigh else { return false }
        return breath.peak * sigma >= config.deepBreathFactor * threshold
    }

    private func advance() -> [EngineOutput] {
        switch config.mode {
        case .morse:
            guard morseEnabled else { return [] }
            // The decoder hands a letter over on its own, so the next pass knows whether the word is now a shortcut.
            var out: [EngineOutput] = []
            var batch = decoder.tick(now: now, pending: isPending, holdForPhrase: composer.phraseCandidate != nil)
            while !batch.isEmpty {
                for decoded in batch {
                    out.append(.decoded(decoded))
                    if case .letter = decoded { out.append(.effect(.buzz)) }
                    if case .command(.undo) = decoded { out.append(.undo(undoPreview())) }
                    out += composer.handle(decoded).map(EngineOutput.effect)
                }
                guard case .letter = batch.last else { break }
                batch = decoder.tick(now: now, pending: isPending, holdForPhrase: composer.phraseCandidate != nil)
            }
            return out
        case .game:
            // The new words shouldn't page past while the detector can't find breaths yet, or the signal is too weak.
            // Cross-off after Go, while still settling: don't score beats (those would all be holds, and no breath
            // can count without a baseline) and don't call `hold` (that used to freeze the 7 s ring). Beats start
            // when settle ends. Once settled, a started cross-off keeps ticking even if the signal is briefly weak.
            if isSettling, isCrossOff, game.started {
                game.deferCrossOffBeats()
                return []
            }
            if isSettling || isHolding, !(isCrossOff && game.started) {
                game.hold(now: now)
                return []
            }
            if isCrossOff { game.startDeferredCrossOffBeats(now: now) }
            // A breath counted at its peak: the step and page timers start once heart rate is back down ("ready"),
            // as they did when breaths counted there.
            if isRelaxing { game.relax(now: now) }
            return play(game.tick(now: now, pending: isPending, formingSince: crossOffForming, level: crossOffLevel))
        }
    }

    /// Reports the game's events, speaking a picked word and dealing the next round's words.
    func play(_ events: [GameEvent]) -> [EngineOutput] {
        var out: [EngineOutput] = []
        for event in events {
            out.append(.game(event))
            switch event {
            case .picked(let choice, _):
                out.append(.effect(.buzz))
                out += composer.say(choice: choice).map(EngineOutput.effect)
                out += deal()
            case .idle:
                composer.endSentence()
                out += deal()
            case .started:
                out.append(.effect(.buzz))
            default:
                break
            }
        }
        return out
    }

    /// The Go button: starts the game, or the reply round on screen, without a deep breath. Settling still has to end
    /// before breaths count; it carries on in the background either way.
    public func start() -> [EngineOutput] {
        guard config.mode == .game, game.isDealt else { return [] }
        return play(game.start(now: now))
    }

    private func deal() -> [EngineOutput] {
        [.game(game.deal(isCrossOff ? crossOffOptions() : composer.wordChoices(), now: now))]
    }

    // For `undo` (UndoGesture.swift).
    func clearDecoder() { decoder = MorseDecoder(config: decoder.config) }
    func cancelGameWord() -> Bool { game.cancelWord(at: now) }
    func redeal() -> [EngineOutput] { deal() }

    /// Shows a reply menu from the reply server as the next round (game mode). Empty, and the round on screen stays,
    /// while a word is part-way, or if the game can't take the menu (`WaveGame.dealReplies`).
    public func dealReplies(_ state: ReplyState) -> [EngineOutput] {
        guard config.mode == .game, game.breaths.isEmpty, game.replyMenu == nil, let id = state.menu_id,
              let cards = state.responses,
              let round = game.dealReplies(menuID: id, cards: cards, transcript: state.transcript, now: now) else { return [] }
        composer.hear(state.transcript)  // the question steers the words dealt after the menu
        return [.game(round)]
    }

    /// Settles the reply round as the reply server did: a confirmed reply is said and learned like a picked word; an
    /// ended menu goes back to vocabulary words.
    public func resolveReply(_ outcome: ReplyOutcome) -> [EngineOutput] {
        guard config.mode == .game, game.replyMenu != nil else { return [] }
        let out = play(game.resolveReply(outcome, now: now))
        return outcome == .ended ? out + deal() : out
    }
}
