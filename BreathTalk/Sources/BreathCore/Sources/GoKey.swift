import Foundation

/// A key pressed in the Mac terminal during a run, one byte from raw input.
///
/// Space is the breath in `keys`; Enter (CR or LF) is the phone's Go button; `q` or Ctrl-D quits; `c` and `m` are the
/// `--hybrid` controls.
public enum TerminalKey: Equatable, Sendable {
    case space, go, quit, arm, resume, other

    public init(byte: UInt8) {
        switch byte {
        case UInt8(ascii: " "): self = .space
        case 10, 13: self = .go
        case UInt8(ascii: "q"), 4: self = .quit
        case UInt8(ascii: "c"): self = .arm
        case UInt8(ascii: "m"): self = .resume
        default: self = .other
        }
    }
}

/// Enter as the Go button on the Mac: starts the wave game, or the reply round on screen, without a deep breath, the
/// same as the phone's Go (`BreathTalkEngine.start()`). The deep-breath start is unchanged.
public enum GoKey {
    /// The terminal's wording. The phone's Game tab says "press Go" in its own copy.
    public static let startHint = "one deep breath or Enter starts the game"
    public static let notStarted = "not started: one deep breath or Enter starts"
    public static let stopped = "no breaths for a while: one deep breath or Enter starts again"
    /// Printed when Enter (or the web page's Go) actually started something.
    public static let startedNote = "started (Go)"

    /// Presses Go. `started` is true only when this press started the game or reply round: not in Morse, before the
    /// first round is dealt, or once already started, it does nothing.
    public static func press(_ engine: BreathTalkEngine) -> (outputs: [EngineOutput], started: Bool) {
        let outputs = engine.start()
        let started = outputs.contains { if case .game(.started) = $0 { true } else { false } }
        return (outputs, started)
    }
}

/// A Go press from another thread (the terminal's key reader, the web page), taken on the run loop's next event.
public final class GoMailbox: @unchecked Sendable {
    private let lock = NSLock()
    private var pressed = false

    public init() {}

    public func press() { lock.withLock { pressed = true } }

    /// True once per press (presses before it was taken count as one).
    public func take() -> Bool { lock.withLock { defer { pressed = false }; return pressed } }
}
