import Darwin
import Foundation
import BreathCore

/// Hold the spacebar for the length of an inhale: 1–2 s is a dot, 5–6 s a dash. Enter is Go (starts the wave game
/// without a deep breath, never a breath). `q` quits.
final class KeyboardSource: SignalSource {
    private let lock = NSLock()
    private var tracker: KeyHoldTracker
    private let started = Date()

    private let hybrid: HybridControlMailbox?
    private let go: GoMailbox?
    var currentTime: Double { now }

    init(toggle: Bool, hybrid: HybridControlMailbox? = nil, go: GoMailbox? = nil) {
        self.hybrid = hybrid
        self.go = go
        let defaults = UserDefaults.standard
        // Stored in units of 15 ms; unset means the system default.
        let initialDelay = (defaults.object(forKey: "InitialKeyRepeat") as? Double).map { $0 * 0.015 } ?? 0.5
        let repeatInterval = (defaults.object(forKey: "KeyRepeat") as? Double).map { $0 * 0.015 } ?? 0.09
        tracker = KeyHoldTracker(toggle: toggle, initialDelay: initialDelay, repeatInterval: repeatInterval)
    }

    var label: String { tracker.toggle ? "keys (tap space to start and stop an inhale)" : "keys (hold space to inhale)" }

    private var now: Double { Date().timeIntervalSince(started) }

    func events() -> AsyncStream<SourceEvent> {
        AsyncStream { continuation in
            Terminal.enableRawInput()
            let reader = Thread { [weak self] in
                var byte: UInt8 = 0
                while read(STDIN_FILENO, &byte, 1) == 1 {
                    guard let self else { return }
                    let key = TerminalKey(byte: byte)
                    if key == .quit { break }
                    switch key {
                    case .space: self.forward(continuation) { $0.space(at: $1) }
                    case .go: self.go?.press()
                    case .arm: self.hybrid?.request(.arm)
                    case .resume: self.hybrid?.request(.resume)
                    case .quit, .other: break
                    }
                }
                continuation.finish()
            }
            reader.start()
            let ticker = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(20))
                    guard let self else { return }
                    self.forward(continuation) { $0.check(at: $1) }
                    continuation.yield(.tick(self.now))
                }
            }
            continuation.onTermination = { _ in
                ticker.cancel()
                Terminal.restore()
            }
        }
    }

    private func forward(_ continuation: AsyncStream<SourceEvent>.Continuation,
                         _ update: (inout KeyHoldTracker, Double) -> [KeyHoldTracker.Event]) {
        let events = lock.withLock { update(&tracker, now) }
        for event in events {
            switch event {
            case .began(let t):
                continuation.yield(.activity(true, at: t))
            case .ended(let start, let end):
                continuation.yield(.breath(.direct(start: start, end: end)))
            }
        }
    }
}
