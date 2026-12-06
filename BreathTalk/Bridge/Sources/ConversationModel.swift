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

    /// The reply server, over Tailscale ("100.81.217.63:8765").
    var serverAddress: String {
        didSet { UserDefaults.standard.set(serverAddress, forKey: "conversationServer") }
    }
    /// The typed fallback: the question, without audio.
    var typed = ""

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
    /// The band's detector has measured the room's noise, so breaths can be read.
    private(set) var bandSettled = false
    /// The phone's own copy of each exchange (Documents/conversation_log.json); the Mac keeps the main log.
    var keepPhoneLog: Bool {
        didSet { UserDefaults.standard.set(keepPhoneLog, forKey: "conversationPhoneLog") }
    }

    /// Sends a breath to the Mac, for the reply server (set by the Bridge).
    @ObservationIgnored var sendToMac: (BridgeMessage) -> Void = { _ in }
    /// Whether `breathtalk live` is linked, so breaths can reach the server (set by the Bridge).
    @ObservationIgnored var isLinked: () -> Bool = { false }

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

    init() {
        let defaults = UserDefaults.standard
        serverAddress = defaults.string(forKey: "conversationServer") ?? ConversationClient.defaultAddress
        keepPhoneLog = defaults.object(forKey: "conversationPhoneLog") as? Bool ?? true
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

    /// Cards are up and breathing a code can pick one.
    var breathPickable: Bool { context != nil && exchange?.picked == nil && stage == .cards }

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
        // A poll that changed nothing leaves the breath prompts on screen.
        if fresh || menuChanged { message = cardsMessage(new, replaced: !fresh && new.source == "ai") }
        if fresh, new.exchangeID != nil { startPolling() }
    }

    private func cardsMessage(_ ex: ConversationExchange, replaced: Bool) -> String? {
        if let error = ex.error, ex.exchangeID == nil { return error }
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
    func tap(_ card: ConversationCard) {
        guard let ex = exchange, ex.picked == nil else { return }
        guard let id = ex.exchangeID, let client else {
            // Offline cards: the Mac can't log it, so the phone just says it.
            finish(ConversationPick(card, via: "tap"),
                   exchange: ex)
            return
        }
        Task {
            do {
                adopt(try await client.pick(exchangeID: id, slot: card.slot))
            } catch {
                message = "\(error.localizedDescription): saying it on the phone only"
                finish(ConversationPick(card, via: "tap"), exchange: ex)
            }
        }
    }

    private func finish(_ pick: ConversationPick, exchange ex: ConversationExchange) {
        polling?.cancel()
        polling = nil
        context = nil
        resetBreaths()
        stage = .picked
        previewSlot = pick.slot
        let key = ex.exchangeID ?? "offline-\(ex.transcript ?? "")-\(pick.slot)"
        guard spoken.insert(key).inserted else { return }
        voice.speak(pick.text)
        message = "Said: “\(pick.text)”"
        if keepPhoneLog { PhoneConversationLog.append(ex, pick: pick) }
    }

    // MARK: Breaths

    /// A band sample (main queue), the same message the Bridge forwards to the Mac.
    func band(_ message: BridgeMessage) {
        bandSamples += 1
        lastBandSample = now
        for event in session.receive(message, at: now) {
            for output in engine.handle(event) {
                if case .symbol(let symbol, _) = output {
                    breath(String(symbol.kind.rawValue), uncertain: symbol.uncertain)
                }
            }
        }
        bandSettled = !engine.isSettling
        // Dots and dashes only: once the detector has settled, stop the engine spelling letters out of them.
        if engine.morseEnabled, bandSettled { engine.setMorseRouting(false) }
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
