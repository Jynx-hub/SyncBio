import Foundation
import BreathCore

/// The live band, through the iPhone bridge: listens for the phone, puts its samples on the Mac's clock, ticks the
/// engine 20 times a second, records the session, mints sign-in tokens when the phone asks, and buzzes the band.
///
/// A connection counts as the phone only after its `hello` carries the link code. Until then nothing it sends is used,
/// it can't get a token, and it can't push the current phone off.
public final class LiveSource: SignalSource, @unchecked Sendable {
    public struct Config: Sendable {
        public var server = BridgeServer.Config()
        /// The code a phone must send in `hello`; nil accepts any phone.
        public var linkCode: String?
        /// Where session recordings go; nil records nothing.
        public var recordDirectory: URL?
        /// Shown while no phone is linked, for networks where Bonjour can't find the Mac.
        public var addressHint: String?
        public var tickInterval = 0.05
        /// Tokens are minted at most this often; a request inside it waits, then gets one.
        public var tokenCooldown = 10.0
        /// A connection that hasn't sent the link code by then is closed.
        public var helloTimeout = 10.0
        /// Link codes are checked at most this often, so a wrong-code guesser gets nowhere fast.
        public var codeCheckInterval = 1.0

        public init() {}
    }

    public typealias TokenProvider = @Sendable () async throws -> SensorBioToken

    public let config: Config
    private let server: BridgeServer
    private let tokenProvider: TokenProvider?
    private let lock = NSLock()
    private let clock = ContinuousClock()
    private let started: ContinuousClock.Instant
    private var session = LiveSession()
    private var phone: (id: BridgeServer.ConnectionID, peer: String)?
    /// Where each connection that hasn't sent the link code yet came from.
    private var pendingPeers: [BridgeServer.ConnectionID: String] = [:]
    private var notices: [String] = []
    private var recorder: SessionRecorder?
    private var lastMint: Double?
    private var mintPending = false
    private var lastCodeCheck: Double?
    private var listeningPort: UInt16?
    private var failureReason: String?
    /// The talk screen and phrase board last sent; nil means the next `show` sends it (a phone just linked).
    private var lastScreen: ScreenState?
    private var lastBoard: [BoardPhrase]?
    /// The board to send a phone that links before the first `show`.
    private var board = BoardPhrase.board
    private var continuation: AsyncStream<SourceEvent>.Continuation?
    private var replySymbolHandler: (@Sendable (ReplySymbol) -> Void)?

    /// A breath from the phone's Word Waves reply round (`BridgeMessage.replySymbol`).
    public struct ReplySymbol: Sendable, Equatable {
        public var menuID: String
        public var eventID: String
        public var symbol: String
        public var uncertain: Bool
        public var signalOK: Bool
    }

    public init(config: Config = Config(), tokenProvider: TokenProvider?) {
        self.config = config
        self.tokenProvider = tokenProvider
        server = BridgeServer(config: config.server)
        started = clock.now
    }

    public var label: String { "live band (iPhone bridge)" }

    /// Why the source stopped on its own (it couldn't listen), if it did.
    public var failure: String? { lock.withLock { failureReason } }

    /// The port it's listening on, once ready (useful with port 0).
    public var port: UInt16? { lock.withLock { listeningPort } }

    /// The session recording, once started.
    public var recordingURL: URL? { lock.withLock { recorder?.url } }

    private var now: Double {
        let elapsed = clock.now - started
        return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18
    }

    public func events() -> AsyncStream<SourceEvent> {
        AsyncStream { continuation in
            lock.withLock { self.continuation = continuation }
            if let directory = config.recordDirectory {
                do {
                    let recorder = try SessionRecorder(directory: directory)
                    lock.withLock { self.recorder = recorder }
                } catch {
                    note("can't record this session: \(error.localizedDescription)")
                }
            }
            let ticker = Task { [weak self, interval = config.tickInterval] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(interval))
                    self?.tick()
                }
            }
            continuation.onTermination = { [weak self] _ in
                ticker.cancel()
                self?.server.stop()
                self?.lock.withLock {
                    // A message the server was already handling may still arrive; with these cleared it's dropped.
                    self?.recorder?.close()
                    self?.recorder = nil
                    self?.continuation = nil
                }
            }
            do {
                try server.start { [weak self] event in self?.handle(event) }
            } catch {
                fail("can't listen for the phone: \(error)")
            }
        }
    }

    /// Ends the stream (the `q` key).
    public func stop() {
        lock.withLock { continuation }?.finish()
    }

    /// Buzzes the band to confirm a letter.
    public func buzz() {
        sendToPhone(.buzz(seconds: 1))
    }

    /// Tells the user, through the band, that breaths can be found now.
    public func cueStart() {
        sendToPhone(.cueStart)
    }

    /// Whether a phone has sent the link code and is still connected.
    public var isPhoneLinked: Bool { lock.withLock { phone != nil } }

    /// Hands every reply-round breath from the phone to `handler` (the reply relay), on the link's queue.
    public func onReplySymbol(_ handler: @escaping @Sendable (ReplySymbol) -> Void) {
        lock.withLock { replySymbolHandler = handler }
    }

    /// Sends the reply server's state to the phone. False if no phone is linked.
    @discardableResult
    public func sendReply(_ state: ReplyState) -> Bool {
        sendToPhone(.reply(state))
    }

    /// Shows the talk screen and phrase board on the phone. Each is sent only when it changed, so a countdown sends
    /// about one message a second. Sent in the caller's order, so the phone never ends on an older screen.
    public func show(_ screen: ScreenState, board: [BoardPhrase]? = nil) {
        let (newBoard, newScreen): ([BoardPhrase]?, ScreenState?) = lock.withLock {
            if let board { self.board = board }
            let newBoard = self.board != lastBoard ? self.board : nil
            lastBoard = self.board
            let newScreen = screen != lastScreen ? screen : nil
            lastScreen = screen
            return (newBoard, newScreen)
        }
        if let newBoard { sendToPhone(.board(phrases: newBoard, emergency: PhraseBoard.emergency)) }
        if let newScreen { sendToPhone(.screen(newScreen)) }
    }

    /// Writes a note of the Mac's own into the session recording (a `pace` cue), on the live clock.
    public func mark(_ note: EventNote) {
        lock.withLock { recorder?.record(.note(note.text), at: now) }
    }

    /// Adds a line to the notices (the panel's log), for things the caller wants shown once the panel is up.
    public func announce(_ text: String) {
        note(text)
    }

    /// What happened since the last call: connections, the phone's notes, token minting.
    public func takeNotices() -> [String] {
        lock.withLock {
            defer { notices.removeAll() }
            return notices
        }
    }

    /// One line on the phone and the band, for the panel.
    public var statusLine: String {
        lock.withLock {
            guard let phone else { return LiveSession.waitingLine(linkCode: config.linkCode, addressHint: config.addressHint) }
            return session.statusLine(peer: phone.peer)
        }
    }

    /// The phone and the band as fields, from the same state as `statusLine`.
    public var linkStatus: LinkStatus {
        lock.withLock {
            session.linkStatus(peer: phone?.peer, linkCode: config.linkCode, addressHint: config.addressHint)
        }
    }

    /// Ticks go out under the same lock as samples, so the engine sees time in order.
    private func tick() {
        lock.withLock { _ = continuation?.yield(.tick(now)) }
    }

    private func handle(_ event: BridgeServer.Event) {
        switch event {
        case .listening(let port):
            lock.withLock { listeningPort = port }
            note(config.server.loopbackOnly
                 ? "listening on 127.0.0.1:\(port) (this Mac only)"
                 : "listening on port \(port), advertised over Bonjour as \(BridgeServer.serviceType)")
        case .connected(let id, let peer):
            // Not the phone until it sends the link code.
            DispatchQueue.global().asyncAfter(deadline: .now() + config.helloTimeout) { [weak self] in
                guard let self, self.lock.withLock({ self.phone?.id != id }) else { return }
                self.server.close(id)
            }
            lock.withLock { pendingPeers[id] = peer }
        case .disconnected(let id, let reason):
            let wasPhone: Bool = lock.withLock {
                pendingPeers[id] = nil
                guard phone?.id == id else { return false }
                phone = nil
                // In the recording too, so `breathtalk inspect` can tell a dropped link from a band that went quiet.
                recorder?.record(.note(EventNote(name: "link.disconnected", detail: reason).text), at: now)
                return true
            }
            if wasPhone { note(LinkNotice.disconnected(reason).text) }
        case .failed(let reason):
            fail("can't listen for the phone: \(reason)")
        case .message(let id, let message):
            if lock.withLock({ phone?.id == id }) {
                receive(message)
            } else if case .hello(let device, let sdk, let code) = message {
                link(id, device: device, sdk: sdk, code: code, hello: message)
            }
            // Anything else from a connection that hasn't sent the link code is ignored.
        }
    }

    private func link(_ id: BridgeServer.ConnectionID, device: String, sdk: String, code: String?, hello: BridgeMessage) {
        if let expected = config.linkCode {
            let allowed: Bool = lock.withLock {
                let t = now
                if let last = lastCodeCheck, t - last < config.codeCheckInterval { return false }
                lastCodeCheck = t
                return true
            }
            guard allowed else {
                server.close(id, after: .refused("too many tries; wait a second and reconnect"))
                return
            }
            guard code == expected else {
                server.close(id, after: .refused("wrong link code; use the one breathtalk live shows"))
                note("turned away \(device): wrong link code")
                return
            }
        }
        let replaced: BridgeServer.ConnectionID? = lock.withLock {
            let old = phone?.id
            let peer = pendingPeers.removeValue(forKey: id) ?? "?"
            phone = (id, peer)
            // In the recording too, so `breathtalk demo` shows where the phone connected from.
            recorder?.record(.note(EventNote(name: "link.connected", detail: peer).text), at: now)
            return old
        }
        if let replaced { server.close(replaced) }
        receive(hello)
        // The board first, so the phone has the rows before a screen highlights one. The screen is left to the next
        // `show` (within a tick), so it can't overtake a newer one.
        let board: [BoardPhrase] = lock.withLock {
            lastBoard = self.board
            lastScreen = nil
            return self.board
        }
        sendToPhone(.board(phrases: board, emergency: PhraseBoard.emergency))
        note(LinkNotice.linked(device: device, sdk: sdk).text)
    }

    private func receive(_ message: BridgeMessage) {
        lock.withLock {
            let arrival = now
            recorder?.record(message, at: arrival)
            for event in session.receive(message, at: arrival) { continuation?.yield(event) }
        }
        switch message {
        case .note(let text):
            note(LinkNotice.phone(text).text)
        case .needToken:
            requestToken()
        case .replySymbol(let menuID, let eventID, let symbol, let uncertain, let signalOK):
            let handler = lock.withLock { replySymbolHandler }
            handler?(ReplySymbol(menuID: menuID, eventID: eventID, symbol: symbol, uncertain: uncertain, signalOK: signalOK))
        default:
            break
        }
    }

    /// Mints a token for the phone. A request inside the cooldown waits for it instead of being refused, so a phone
    /// that reconnects mid-sign-in still gets one, and several requests in a row share one token.
    private func requestToken() {
        guard let tokenProvider else {
            sendToPhone(.tokenFailed("The Mac has no SDK key. Put SENSORBIO_SDK_KEY in BreathTalk/.env and restart breathtalk live."))
            note("the phone asked to sign in, but there's no SDK key (SENSORBIO_SDK_KEY in BreathTalk/.env)")
            return
        }
        let wait: Double? = lock.withLock {
            guard !mintPending else { return nil }
            mintPending = true
            return lastMint.map { max(0, $0 + config.tokenCooldown - now) } ?? 0
        }
        guard let wait else { return }
        note(wait > 0 ? "the phone asked to sign in; minting a token in \(Int(wait.rounded(.up))) s"
                      : "the phone asked to sign in; minting a single-use token…")
        Task {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            let result: Result<SensorBioToken, Error>
            do { result = .success(try await tokenProvider()) } catch { result = .failure(error) }
            lock.withLock {
                lastMint = now
                mintPending = false
            }
            switch result {
            case .success(let token):
                let sent = sendToPhone(.token(sdkToken: token.sdkToken, organizationId: token.organizationId))
                note(sent ? "sent the phone a sign-in token" : "minted a token, but the phone had gone; it will ask again")
            case .failure(let error):
                sendToPhone(.tokenFailed("\(error)"))
                note("couldn't mint a token: \(error)")
            }
        }
    }

    @discardableResult
    private func sendToPhone(_ message: BridgeMessage) -> Bool {
        guard let id = lock.withLock({ phone?.id }) else { return false }
        server.send(message, to: id)
        return true
    }

    private func note(_ text: String) {
        lock.withLock { notices.append(text) }
    }

    private func fail(_ reason: String) {
        let continuation = lock.withLock {
            failureReason = reason
            notices.append(reason)
            return self.continuation
        }
        continuation?.finish()
    }
}
