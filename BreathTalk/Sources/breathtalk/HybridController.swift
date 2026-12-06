import Foundation
import BreathCore

/// Keyboard-only demonstration controls. The original source ignores these unless --hybrid is set.
final class HybridControlMailbox: @unchecked Sendable {
    enum Command { case arm, resume }
    private let lock = NSLock()
    private var pending: Command?
    func request(_ command: Command) { lock.withLock { pending = command } }
    func take() -> Command? { lock.withLock { defer { pending = nil }; return pending } }
    var resumeRequested: Bool { lock.withLock { if case .resume? = pending { return true }; return false } }
}

/// All mode changes and responses are serialized by the existing Runner's event loop.
/// Uses keyboard simulation only until the wearable's quality and intent signals are validated.
@MainActor
final class HybridController {
    private let controls: HybridControlMailbox
    private let clock: () -> Double
    private let client = BreathCodeClient()
    private var router = ModeRouter()
    private var context: ContextSession?
    private var armedAt = 0.0
    private var nextCheck = 0.0

    init(controls: HybridControlMailbox, clock: @escaping () -> Double) {
        self.controls = controls
        self.clock = clock
    }

    func start(engine: BreathTalkEngine, display: Display) {
        display.note("Hybrid keyboard demo: c = arm fresh server menu; m = return to Morse; q = quit.", engine: engine)
    }

    func tick(engine: BreathTalkEngine, display: Display) async {
        if let command = controls.take() {
            switch command {
            case .arm:
                guard router.mode == .morse, engine.canSwitchMode else {
                    display.note("Finish the current Morse word or return with m first.", engine: engine); return
                }
                do {
                    let state = try await client.state()
                    guard !controls.resumeRequested, let session = ContextSession(state: state),
                          let cards = state.responses, cards.allSatisfy({ card in
                              !card.text.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
                          }) else {
                        display.note("No fresh usable menu. Create one on the Python server, then press c.", engine: engine); return
                    }
                    guard engine.setMorseRouting(false), router.arm(menuID: session.menuID, morseIdle: true, breathPending: false) else { return }
                    context = session
                    armedAt = clock()
                    nextCheck = armedAt + 1
                    display.note("CONTEXTUAL MODE (simulated breaths). Select two symbols, then dot confirms; dash rejects.", engine: engine)
                    for card in cards { display.note("  \(card.code)  \(card.text)", engine: engine) }
                } catch {
                    display.note("BreathCode server unavailable. Morse is still active.", engine: engine)
                }
            case .resume:
                if let session = context {
                    end(session.menuID, engine: engine, display: display)
                    _ = try? await client.cancel(menuID: session.menuID)
                }
                if router.mode == .draining {
                    guard !engine.isPending, engine.setMorseRouting(true, notBefore: clock()), router.resumeMorse(breathPending: false) else {
                        display.note("Wait until the current inhale ends, then press m again.", engine: engine); return
                    }
                    display.note("MORSE MODE: spelling and phrase shortcuts active.", engine: engine)
                }
            }
        }
        // Poll only while a menu is armed. Never treat a state read as speech.
        guard let session = context, clock() >= nextCheck else { return }
        nextCheck = clock() + 1
        do {
            let state = try await client.state()
            guard state.menu_id == session.menuID, ["ready", "receiving", "confirm"].contains(state.phase) else {
                end(session.menuID, engine: engine, display: display); return
            }
            if state.event == "selection_expired" || (state.phase == "ready" && state.pattern.isEmpty) {
                _ = context?.receive(state, symbol: "", reliable: false)
                if state.event == "selection_expired" { display.note("Selection expired. Start the pattern again.", engine: engine) }
            }
        } catch {
            end(session.menuID, engine: engine, display: display)
        }
    }

    func symbol(_ symbol: Symbol, breath: BreathEvent, engine: BreathTalkEngine, display: Display) async -> String? {
        guard case .contextual(let id) = router.destination(), var session = context,
              !controls.resumeRequested, breath.origin == .direct, breath.start >= armedAt else { return nil }
        let kind = String(symbol.kind.rawValue)
        do {
            let reply = try await client.feed(menuID: id, symbol: kind, uncertain: symbol.uncertain, signalOK: true)
            // A queued cancellation suppresses speech even if a request was already in flight.
            guard !controls.resumeRequested else { return nil }
            let result = session.receive(reply, symbol: kind, reliable: !symbol.uncertain)
            context = session
            switch result {
            case .pending: display.note("Context: \(reply.event) \(reply.pattern)", engine: engine)
            case .preview(let text): display.note("PREVIEW: \(text) | dot confirm / dash reject", engine: engine)
            case .speak(let text):
                end(id, engine: engine, display: display)
                return text
            case .end: end(id, engine: engine, display: display)
            }
        } catch {
            end(id, engine: engine, display: display)
        }
        return nil
    }

    private func end(_ id: String, engine: BreathTalkEngine, display: Display) {
        router.end(menuID: id)
        context = nil
        display.note("Context ended. Input paused; press m when ready to resume Morse.", engine: engine)
    }

    func finish() async {
        if let session = context { _ = try? await client.cancel(menuID: session.menuID) }
        context = nil
    }
}
