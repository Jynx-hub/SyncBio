import Foundation
import BreathCore

/// Carries Ryan's reply menus to the phone's Word Waves game, and the game's breaths back. The reply server
/// (`breathcode/breath_language_server.py`) only listens on this Mac, so `breathtalk live` relays for the phone.
///
/// About once a second while a phone is linked it reads the server's state: a fresh menu goes to the phone, and so does
/// any change to the open menu's progress (a timeout clearing the pattern, the menu closing). Each breath from the phone
/// goes to the server as one `/symbol` call, and the server's answer goes straight back. The server decides everything:
/// the preview, the confirm, the resets. Nothing is retried: a breath the server may or may not have counted ends the
/// round instead of being sent again.
public actor ReplyRelay {
    public typealias Send = @Sendable (ReplyState) -> Bool

    private let client: BreathCodeClient
    private let send: Send
    private let isLinked: @Sendable () -> Bool
    private let note: @Sendable (String) -> Void
    /// What the phone last heard about the current menu.
    private var lastSent: ReplyState?
    private var wasLinked = false
    private var reachable: Bool?
    /// Goes up with every breath's answer, so a state read before that breath can't overwrite it.
    private var answers = 0
    /// Every server call runs after the one before it: the client refuses overlapping calls.
    private var tail: Task<Void, Never>?
    private var loop: Task<Void, Never>?

    public init(client: BreathCodeClient = BreathCodeClient(), send: @escaping Send,
                isLinked: @escaping @Sendable () -> Bool, note: @escaping @Sendable (String) -> Void) {
        self.client = client
        self.send = send
        self.isLinked = isLinked
        self.note = note
    }

    /// Polls every `interval` seconds until `stop`.
    public func start(interval: Double = 1) {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.poll()
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    public func stop() {
        loop?.cancel()
        loop = nil
    }

    /// One read of the server's state, relayed if the phone needs it.
    public func poll() async {
        guard isLinked() else {
            wasLinked = false
            return
        }
        // A phone that just linked hasn't heard of any menu.
        if !wasLinked {
            wasLinked = true
            lastSent = nil
        }
        let answered = answers
        let result: Result<ReplyState, Error> = await serial { [client] in
            do { return .success(try await client.state()) } catch { return .failure(error) }
        }
        guard answers == answered else { return }
        switch result {
        case .success(let state):
            if reachable != true {
                reachable = true
                note("reply server found: AI replies show up in the phone's Word Waves")
            }
            relay(polled: state)
        case .failure(let error):
            if case BreathCodeClient.ClientError.busy = error { return }
            if reachable != false {
                reachable = false
                note("no reply server on 127.0.0.1:8765; the phone's Word Waves uses vocabulary words")
            }
            if let open = lastSent, open.isOpen, let id = open.menu_id { forward(Self.ended(id)) }
        }
    }

    /// Passes one breath from the phone to the server, and the server's answer back.
    public func feed(menuID: String, eventID: String, symbol: String, uncertain: Bool, signalOK: Bool) async {
        let result: Result<ReplyState, Error> = await serial { [client] in
            do {
                return .success(try await client.feed(menuID: menuID, eventID: eventID, symbol: symbol,
                                                      uncertain: uncertain, signalOK: signalOK))
            } catch {
                return .failure(error)
            }
        }
        answers += 1
        let flags = (uncertain ? " unsure" : "") + (signalOK ? "" : " weak-signal")
        switch result {
        case .success(let reply):
            note("reply breath \(symbol)\(flags) → \(reply.event)")
            forward(reply)
        case .failure:
            // Counted or not, the breath is gone: end the round rather than guess. The server's menu is closed too, so
            // a later breath can't land on it.
            note("the reply server didn't answer a breath; the reply round ended")
            forward(Self.ended(menuID))
            _ = await serial { [client] in try? await client.cancel(menuID: menuID) }
        }
    }

    private func relay(polled state: ReplyState) {
        if state.isOpen, let id = state.menu_id {
            if lastSent?.menu_id != id {
                // Only an untouched menu: the phone can't join a pattern part-way.
                guard ContextSession(state: state) != nil else { return }
                note("reply menu sent to the phone (\(state.responses?.count ?? 0) replies): one deep breath starts it")
                forward(state)
            } else if let last = lastSent, last.phase != state.phase || last.pattern != state.pattern {
                forward(state)
            }
        } else if let last = lastSent, last.isOpen {
            forward(state.menu_id == last.menu_id ? state : Self.ended(last.menu_id ?? ""))
        }
    }

    private func forward(_ state: ReplyState) {
        lastSent = state
        _ = send(state)
    }

    /// The round is over without the server saying so (it went away, or a breath got no answer).
    static func ended(_ menuID: String) -> ReplyState {
        ReplyState(event: "relay_ended", phase: "inactive", menu_id: menuID)
    }

    private func serial<T: Sendable>(_ work: @escaping @Sendable () async -> T) async -> T {
        let previous = tail
        let task = Task<T, Never> {
            await previous?.value
            return await work()
        }
        tail = Task { _ = await task.value }
        return await task.value
    }
}
