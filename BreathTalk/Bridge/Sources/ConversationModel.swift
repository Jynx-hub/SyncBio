import Foundation
import Observation
import BreathCore
import BreathLink

/// The Conversation tab: record the person talking to the user, send it to the reply server on the Mac (which
/// transcribes it with OpenAI and suggests replies), show up to four reply cards with their breath codes, and let the
/// user pick one by breathing its code on the band. The phone then says it out loud.
///
/// Breath picks use the path the Word Waves reply round already uses: the cards are the server's active menu,
/// `breathtalk live` relays it here, each breath goes back as `replySymbol`, and the server's answer comes back as
/// `.reply`. The server logs the pick itself. No scanning here: a card is picked by its code (2 breaths) and a short
/// breath to confirm. A tap on a card is the fallback when there's no band.
@MainActor @Observable
final class ConversationModel {
    enum Stage: Equatable { case idle, recording, sending, cards, picked }

    /// How a card is picked with the band. Breath / hold (the default) is the Game tab's cross-off: each card shows a
    /// code of beats, B = breathe and H = hold, and the card whose code you give is said. It runs on the phone with
    /// the Game tab's detection and needs no Mac link. Dots & dashes is the reply server's own code (• short, — long,
    /// then a short breath to confirm), through `breathtalk live`.
    enum PickMode: String, CaseIterable, Identifiable {
        case breathHold = "Breath / hold"
        case codes = "Dots & dashes"
        var id: String { rawValue }
    }

    /// The reply server, over Tailscale ("100.81.217.63:8765").
    var serverAddress: String {
        didSet { UserDefaults.standard.set(serverAddress, forKey: "conversationServer") }
    }
    /// The typed fallback: the question, without audio.
    var typed = ""
    var pickMode: PickMode {
        didSet {
            guard pickMode != oldValue else { return }
            UserDefaults.standard.set(pickMode.rawValue, forKey: "conversationPickMode")
            resetBreaths()
            guard stage == .cards, exchange?.picked == nil else { return }
            if pickMode == .breathHold {
                armCross(exchange?.cards ?? [])
                message = cardsMessage(exchange, replaced: false)
            } else {
                disarmCross()
                message = exchange.flatMap { cardsMessage($0, replaced: false) }
            }
        }
    }

    private(set) var stage = Stage.idle
    private(set) var exchange: ConversationExchange?
    /// While recording: the meter level (dBFS) and seconds so far.
    private(set) var level: Double?
    private(set) var seconds: Double = 0
    private(set) var message: String?
    /// The card the server previewed, waiting for a short breath to say it or a long one to go back.
    private(set) var previewSlot: Int?
    /// The breaths the server has counted on the open cards ("." / ".-").
    private(set) var pattern = ""
    private(set) var bandSamples = 0
    /// Whether the Conversation tab is on screen (set by the Bridge on every tab change). One band feeds every tab, and
    /// only the one in front may act on it: off screen the band only keeps the pipelines settling.
    private(set) var isOnScreen = false
    /// The band's detector has measured the room's noise, so breaths can be read.
    private(set) var bandSettled = false
    /// Breath / hold picking, while cards are up: each card's code, and what the round shows (`CardCrossOff`).
    private(set) var crossCodes: [CardCodes.Assignment] = []
    private(set) var cross: CardCrossOff.State?
    /// Seconds left in the open beat.
    private(set) var crossRemaining: Double?
    /// The phone's own copy of each exchange (Documents/conversation_log.json); the Mac keeps the main log.
    var keepPhoneLog: Bool {
        didSet { UserDefaults.standard.set(keepPhoneLog, forKey: "conversationPhoneLog") }
    }
    /// What the breath / hold panel shows: when each card was crossed off, the beats so far and the pick. It outlives
    /// the round, so the final pick stays on screen.
    private(set) var board = CardCrossOffBoard()

    /// Sends a breath to the Mac, for the reply server (set by the Bridge).
    @ObservationIgnored var sendToMac: (BridgeMessage) -> Void = { _ in }
    /// Whether `breathtalk live` is linked, so breaths can reach the server (set by the Bridge).
    @ObservationIgnored var isLinked: () -> Bool = { false }
    /// The big-breath filter (σ) for breath / hold picking, for a pipeline with the given σ: the Game tab's setting
    /// (set by the Bridge).
    @ObservationIgnored var minPeak: (Double?) -> Double = { _ in CrossOffOptions.defaultMinPeak }

    @ObservationIgnored private let recorder = ConversationRecorder()
    @ObservationIgnored private let voice = ConversationVoice()
    /// Its own engine on the band's streams, for dots and dashes only (Morse spelling is switched off once settled).
    /// Its vocabulary is in memory: nothing here changes the saved one.
    @ObservationIgnored private var engine: BreathTalkEngine
    @ObservationIgnored private var session = LiveSession()
    @ObservationIgnored private let clock = ContinuousClock()
    @ObservationIgnored private let started: ContinuousClock.Instant
    @ObservationIgnored private var lastBandSample: Double?
    /// Only a card the server previewed can be said (the Game's rule).
    @ObservationIgnored private var context: ContextSession?
    @ObservationIgnored private var sentBreath: (symbol: String, reliable: Bool)?
    @ObservationIgnored private var breathQueue: [(symbol: String, uncertain: Bool, signalOK: Bool)] = []
    /// Exchanges already spoken, so a pick heard from both the relay and a poll is said once.
    @ObservationIgnored private var spoken = Set<String>()
    @ObservationIgnored private var polling: Task<Void, Never>?
    /// Breath / hold picking: the round on the cards, the band's pipeline (kept settling while no round runs, so a round
    /// starts settled), and the timer that moves the beat on.
    @ObservationIgnored private var round: CardCrossOff?
    @ObservationIgnored private var bandPipeline = CardCrossOff.makePipeline()
    @ObservationIgnored private var ticking: Task<Void, Never>?
    /// How the pick being sent to the server was made, for the phone's own log.
    @ObservationIgnored private var pendingVia: String?

    init() {
        let defaults = UserDefaults.standard
        serverAddress = defaults.string(forKey: "conversationServer") ?? ConversationClient.defaultAddress
        keepPhoneLog = defaults.object(forKey: "conversationPhoneLog") as? Bool ?? true
        pickMode = defaults.string(forKey: "conversationPickMode").flatMap(PickMode.init(rawValue:)) ?? .breathHold
        started = clock.now
        engine = BreathTalkEngine(config: BreathTalkEngine.Config(),
                                  composer: Composer(store: InMemoryVocabularyStore()))
        recorder.onLevel = { [weak self] level, seconds in
            self?.level = level
            self?.seconds = seconds
        }
        recorder.onFinish = { [weak self] url, reason, spoke in self?.recorded(url, reason: reason, spoke: spoke) }
    }

    private var now: Double { (clock.now - started) / .seconds(1) }
    private var client: ConversationClient? { ConversationClient(address: serverAddress) }

    /// Cards are up and breathing the server's dots-and-dashes code can pick one.
    var breathPickable: Bool { pickMode == .codes && context != nil && exchange?.picked == nil && stage == .cards }
    /// Cards are up and a breath / hold round is running on them.
    var crossPickable: Bool { pickMode == .breathHold && round != nil && exchange?.picked == nil && stage == .cards }
    /// The card's breath / hold code ("B·H"), or nil for a card with no code (a repeat, or a fifth).
    func crossLabel(_ card: ConversationCard) -> String? { crossCodes.first { $0.slot == card.slot }?.label }
    /// The breath / hold round has started (a big breath or Start).
    var crossStarted: Bool { crossPickable && cross?.started == true }
    /// The cross-off panel is up: while a round runs, and while its pick is being said or has been said.
    var crossPanelVisible: Bool {
        crossPickable || (board.pickedSlot != nil && !board.assignments.isEmpty && (stage == .cards || stage == .picked))
    }

    // MARK: Asking

    /// Record, or (a second tap) stop and send.
    func toggleRecording() {
        if recorder.isRecording {
            recorder.stop()
            return
        }
        Task {
            do {
                closeCards()
                message = "Listening… stops after 1.5 s of quiet"
                level = nil
                seconds = 0
                stage = .recording
                try await recorder.start()
            } catch {
                stage = .idle
                message = error.localizedDescription
            }
        }
    }

    /// The tab went away mid-recording.
    func discardRecording() {
        recorder.discard()
        if stage == .recording { stage = .idle; message = nil }
    }

    private func recorded(_ url: URL?, reason: SilenceEndpointer.StopReason?, spoke: Bool) {
        level = nil
        guard let url else { stage = .idle; return }
        if reason == .noSpeech {
            recorder.deleteFile()
            stage = .idle
            message = "Didn't hear anyone: tap Record and talk, or type the question"
            return
        }
        guard let audio = try? Data(contentsOf: url), let client else {
            recorder.deleteFile()
            stage = .idle
            message = "Couldn't read the recording"
            return
        }
        recorder.deleteFile()
        stage = .sending
        message = "Sending to the Mac…"
        Task {
            do {
                adopt(try await client.hear(audio: audio, contentType: "audio/wav"))
            } catch {
                adopt(.offline(question: nil, error: unreachable(error)))
            }
        }
    }

    func sendTyped() {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, stage != .recording, stage != .sending else { return }
        closeCards()
        stage = .sending
        message = "Asking the Mac…"
        Task {
            do {
                guard let client else { throw ConversationClient.Failure.unreachable }
                adopt(try await client.hear(text: text))
                typed = ""
            } catch {
                adopt(.offline(question: text, error: unreachable(error)))
            }
        }
    }

    private func unreachable(_ error: Error) -> String {
        "\(error.localizedDescription) at \(serverAddress). Tap a card; check Tailscale and the server's --phone-host."
    }

    /// Done with these cards: close their menu on the server so no breath lands on it.
    func clear() {
        closeCards()
        exchange = nil
        stage = .idle
        message = nil
    }

    private func closeCards() {
        polling?.cancel()
        polling = nil
        if let ex = exchange, ex.picked == nil, let menu = ex.menuID, let client {
            Task { await client.cancel(menuID: menu) }
        }
        resetBreaths()
        context = nil
        disarmCross()
        board = CardCrossOffBoard()
    }

    // MARK: Cards

    /// A fresh answer from the server (or the phone's own offline cards).
    private func adopt(_ new: ConversationExchange) {
        let menuChanged = new.menuID != exchange?.menuID || new.exchangeID != exchange?.exchangeID
        exchange = new
        if let picked = new.picked {
            finish(picked, exchange: new)
            return
        }
        let fresh = stage != .cards
        stage = .cards
        if menuChanged {
            resetBreaths()
            context = new.menuState.flatMap(ContextSession.init(state:))
        }
        // Breath / hold: new cards mean new codes, so a round on the old ones starts over. A poll that changed nothing keeps it.
        let recoded = pickMode == .breathHold && armCross(new.cards ?? [])
        // A poll that changed nothing leaves the breath prompts on screen.
        if fresh || menuChanged || (recoded && !fresh) {
            message = cardsMessage(new, replaced: !fresh && (new.source == "ai" || recoded))
        }
        if fresh, new.exchangeID != nil { startPolling() }
    }

    private func cardsMessage(_ ex: ConversationExchange?, replaced: Bool) -> String? {
        guard let ex else { return nil }
        if let error = ex.error, ex.exchangeID == nil { return error }
        if pickMode == .breathHold {
            if replaced { return "AI replies added: the codes changed, start again" }
            if ex.heard == false { return "Didn't catch that (\(ex.error ?? "no words")): ask again, or tap a card" }
            return "Take one big breath (or press Go), then on each beat breathe (B) or hold (H)"
        }
        if replaced { return "AI replies added: start the code again" }
        if ex.heard == false { return "Didn't catch that (\(ex.error ?? "no words")): ask again, or pick a card" }
        if ex.menuID == nil { return "Tap a card (a Word Waves round holds the breath menu)" }
        if !isLinked() { return "Breath picks need breathtalk live on the Mac: tap a card for now" }
        return "Breathe a card's code, then a short breath to say it"
    }

    /// Keeps up with the server: AI cards replacing the rule cards, and a pick the relay's answer didn't bring.
    private func startPolling() {
        polling?.cancel()
        polling = Task { [weak self] in
            while !Task.isCancelled {
                let fast = self?.exchange?.aiPending == true
                try? await Task.sleep(for: .milliseconds(fast ? 500 : 1000))
                guard !Task.isCancelled, let self, self.stage == .cards, let client = self.client else { return }
                guard let polled = try? await client.poll(), !Task.isCancelled else { continue }
                // Only this exchange: a newer one from elsewhere doesn't take over the screen.
                guard polled.exchangeID == self.exchange?.exchangeID else { return }
                self.adopt(polled)
            }
        }
    }

    /// The fallback pick, for no band.
    func tap(_ card: ConversationCard) { choose(card, via: "tap") }

    /// Says a card: through the server, so it logs the pick and closes the menu, or on the phone alone when the server
    /// can't be reached. `via` is "tap" or "breathhold" (the phone's log; the server records either as a tap).
    private func choose(_ card: ConversationCard, via: String) {
        guard let ex = exchange, ex.picked == nil else { return }
        // The first pick wins: a tap while a breath pick is being sent doesn't send a second /pick.
        guard board.pick(slot: card.slot, via: via, at: Date().timeIntervalSinceReferenceDate) else { return }
        disarmCross()
        guard let id = ex.exchangeID, let client else {
            // Offline cards: the Mac can't log it, so the phone just says it.
            finish(ConversationPick(card, via: via), exchange: ex)
            return
        }
        pendingVia = via
        Task {
            do {
                adopt(try await client.pick(exchangeID: id, slot: card.slot))
            } catch {
                message = "\(error.localizedDescription): saying it on the phone only"
                finish(ConversationPick(card, via: via), exchange: ex)
            }
        }
    }

    private func finish(_ served: ConversationPick, exchange ex: ConversationExchange) {
        polling?.cancel()
        polling = nil
        context = nil
        resetBreaths()
        disarmCross()
        // A breath / hold pick the server logged as a tap is the phone's own breath / hold pick.
        let pick = pendingVia.map { ConversationPick(slot: served.slot, code: served.code, text: served.text,
                                                     source: served.source, via: $0) } ?? served
        pendingVia = nil
        stage = .picked
        previewSlot = pick.slot
        let key = ex.exchangeID ?? "offline-\(ex.transcript ?? "")-\(pick.slot)"
        guard spoken.insert(key).inserted else { return }
        voice.speak(pick.text)
        message = "Said: “\(pick.text)”"
        if keepPhoneLog { PhoneConversationLog.append(ex, pick: pick) }
    }

    // MARK: Breath / hold picking

    /// Runs a cross-off round on the cards, unless one is already running on these same cards. True when an earlier
    /// round was replaced by one on new cards.
    @discardableResult
    private func armCross(_ cards: [ConversationCard]) -> Bool {
        if let round, round.sameCards(as: cards) { return false }
        let replaced = round != nil
        disarmCross()
        guard let new = CardCrossOff(cards: cards, minPeak: minPeak(bandPipeline.detector.sigma), pipeline: bandPipeline) else { return false }
        round = new
        crossCodes = new.assignments
        new.handle(.tick(now))
        refreshCross()
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                guard let self, let round = self.round else { return }
                self.applyCross(round.handle(.tick(self.now)))
            }
        }
        return replaced
    }

    /// Ends the round (a pick, new cards, a mode change) and keeps its band pipeline settled for the next one.
    private func disarmCross() {
        ticking?.cancel()
        ticking = nil
        if let round { bandPipeline = round.engine.pipeline }
        round = nil
        crossCodes = []
        cross = nil
        crossRemaining = nil
    }

    private func applyCross(_ update: CardCrossOff.Update) {
        if let picked = update.picked {
            previewSlot = picked.slot
            message = "Picked “\(picked.text)” (\(picked.label))"
            refreshCross()
            if let card = exchange?.cards?.first(where: { $0.slot == picked.slot }) { choose(card, via: "breathhold") }
            return
        }
        if let text = update.message { message = text }
        refreshCross()
    }

    private func refreshCross() {
        guard let round else { return }
        let state = round.state
        if state != cross { cross = state }
        crossRemaining = round.beatRemaining()
        var next = board
        next.observe(round.assignments, state: state, at: Date().timeIntervalSinceReferenceDate)
        if next != board { board = next }
    }

    /// The Start button: starts the round without a big breath.
    func start() {
        guard let round else { return }
        applyCross(round.go())
    }

    /// Clears the beats so far and starts the first beat again.
    func resetRound() {
        guard let round else { return }
        applyCross(round.reset())
    }

    /// The no-band test button: a big deliberate breath that began a second ago, as the band's detector would report it.
    func testBigBreath() {
        guard let round else { return }
        let end = now
        applyCross(round.handle(.breath(BreathEvent(start: end - 1.5, end: end, width: 1.5, rise: 0.75, climb: 0.75,
                                                    peak: 12, origin: .detected))))
    }

    // MARK: Breaths

    /// A band sample (main queue), the same message the Bridge forwards to the Mac.
    func band(_ message: BridgeMessage) {
        bandSamples += 1
        lastBandSample = now
        for event in session.receive(message, at: now) {
            guard isOnScreen else {
                if case .sample(let sample) = event {
                    _ = bandPipeline.ingest(sample)
                    engine.settle(sample)
                }
                continue
            }
            // Breath / hold: the round reads the band; with no round the band's pipeline just keeps settling.
            if let round {
                applyCross(round.handle(event))
            } else if case .sample(let sample) = event {
                _ = bandPipeline.ingest(sample)
            }
            for output in engine.handle(event) {
                if case .symbol(let symbol, _) = output {
                    breath(String(symbol.kind.rawValue), uncertain: symbol.uncertain)
                }
            }
        }
        bandSettled = pickMode == .breathHold ? (round?.engine.pipeline ?? bandPipeline).detector.sigma != nil
            : !engine.isSettling
        // Dots and dashes only: once the detector has settled, stop the engine spelling letters out of them.
        if engine.morseEnabled, bandSettled { engine.setMorseRouting(false) }
    }

    /// The Conversation tab came on screen or went away. Going away ends the breath round, keeping its pipeline
    /// settled, so nothing the band reads in the background picks a card; coming back starts a fresh round on the cards
    /// still waiting for a pick, which waits for its own start breath.
    func setOnScreen(_ onScreen: Bool) {
        guard onScreen != isOnScreen else { return }
        isOnScreen = onScreen
        guard onScreen else {
            disarmCross()
            return
        }
        guard pickMode == .breathHold, stage == .cards, exchange?.picked == nil, let cards = exchange?.cards else { return }
        armCross(cards)
        message = cardsMessage(exchange, replaced: false)
    }

    /// The no-band test buttons: a short or long breath, sent as if the band had read it.
    func testBreath(_ symbol: String) {
        breath(symbol, uncertain: false, signalOK: true)
    }

    private func breath(_ symbol: String, uncertain: Bool, signalOK: Bool? = nil) {
        guard breathPickable, isLinked() else { return }
        let ok = signalOK ?? (lastBandSample.map { now - $0 < 3 } == true)
        if sentBreath == nil {
            sendBreath(symbol, uncertain: uncertain, signalOK: ok)
        } else if breathQueue.count < 3 {
            breathQueue.append((symbol, uncertain, ok))
        }
    }

    private func sendBreath(_ symbol: String, uncertain: Bool, signalOK: Bool) {
        guard let menu = context?.menuID else { return }
        sentBreath = (symbol, !uncertain && signalOK)
        sendToMac(.replySymbol(menuID: menu, eventID: UUID().uuidString, symbol: symbol, uncertain: uncertain,
                               signalOK: signalOK))
    }

    private func resetBreaths() {
        sentBreath = nil
        breathQueue = []
        pattern = ""
        previewSlot = nil
    }

    /// Whether a relayed reply-server state belongs to this tab rather than the Game's reply round.
    func claims(_ state: ReplyState) -> Bool {
        guard let id = state.menu_id else { return false }
        if id == exchange?.menuID { return true }
        // A menu that showed up before `/hear` answered, or the AI's replacement before the next poll.
        return stage == .sending || (stage == .cards && exchange?.aiPending == true)
    }

    /// The reply server's answer to a breath (or a polled change), relayed by the Mac.
    func reply(_ state: ReplyState) {
        guard let id = state.menu_id, var session = context, id == session.menuID else {
            // Not the menu on screen (the AI replaced it): the next poll brings the new cards.
            return
        }
        let sent = sentBreath ?? ("", false)
        if !Self.pollEvents.contains(state.event) { sentBreath = nil }
        let outcome = session.receive(state, symbol: sent.symbol, reliable: sent.reliable)
        context = session
        pattern = state.pattern
        switch outcome {
        case .speak(let text):
            if let ex = exchange, let card = ex.cards?.first(where: { $0.text == text }) {
                finish(ConversationPick(card, via: "breath"), exchange: ex)
            }
            return
        case .preview(let text):
            previewSlot = exchange?.cards?.first(where: { $0.text == text })?.slot
            message = "“\(text)”: short breath says it, long breath goes back"
        case .end:
            context = nil
            resetBreaths()
            message = "These cards closed: ask again, or tap a card"
            Task { [weak self] in
                guard let self, let client = self.client, let polled = try? await client.poll(),
                      polled.exchangeID == self.exchange?.exchangeID else { return }
                self.adopt(polled)
            }
            return
        case .pending:
            if Self.restartEvents.contains(state.event) {
                breathQueue = []
                previewSlot = nil
                message = Self.restartMessage(state.event)
            } else if state.event == "symbol_received" {
                message = "\(ConversationExchange.codeGlyphs(state.pattern)) …"
            }
        }
        if sentBreath == nil, !breathQueue.isEmpty {
            let next = breathQueue.removeFirst()
            sendBreath(next.symbol, uncertain: next.uncertain, signalOK: next.signalOK)
        }
    }

    /// The Mac went away: breaths can't reach the server, but taps still can.
    func linkLost() {
        guard context != nil else { return }
        resetBreaths()
        if stage == .cards { message = "Lost the Mac link: tap a card" }
    }

    private static let pollEvents: Set<String> = ["state", "selection_expired", "menu_expired"]
    private static let restartEvents: Set<String> = ["selection_expired", "rejected", "uncertain_input", "poor_signal",
                                                     "unassigned_code"]

    private static func restartMessage(_ event: String) -> String {
        switch event {
        case "rejected": "Went back: breathe a card's code again"
        case "uncertain_input": "Unsure breath: go clearly short or long, from the start"
        case "poor_signal": "Weak band signal: start the code again"
        case "selection_expired": "Too long between breaths: start the code again"
        default: "No card has that code: start again"
        }
    }
}

/// The phone's own copy of each exchange, in the app's Documents folder (never synced to git; iOS backs it up with
/// the app). The Mac's log (breathcode/.local/conversation_log.json) is the one that ranks future replies.
enum PhoneConversationLog {
    struct Entry: Codable {
        var time: String
        var partner: String?
        var input: String?
        var source: String?
        var cards: [ConversationCard]
        var picked: ConversationPick
    }

    struct File: Codable {
        var version = 1
        var exchanges: [Entry] = []
    }

    static var url: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("conversation_log.json")
    }

    static func append(_ ex: ConversationExchange, pick: ConversationPick) {
        guard let url else { return }
        var file = (try? JSONDecoder().decode(File.self, from: Data(contentsOf: url))) ?? File()
        file.exchanges.append(Entry(time: ISO8601DateFormatter().string(from: Date()), partner: ex.transcript,
                                    input: ex.input, source: ex.source, cards: ex.cards ?? [], picked: pick))
        if file.exchanges.count > 200 { file.exchanges.removeFirst(file.exchanges.count - 200) }
        guard let data = try? JSONEncoder().encode(file) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}
