import Foundation

/// Turns spacebar presses into inhale start and end times.
///
/// Terminals send no key-up, so a release is the moment the key's auto-repeat stops. The repeat timing starts from the
/// system settings and is then learned from the keyboard. In `toggle` mode one tap starts an inhale and the next ends it.
public struct KeyHoldTracker: Sendable {
    public enum Event: Sendable, Equatable {
        case began(at: Double)
        case ended(start: Double, end: Double)
    }

    public let toggle: Bool
    public private(set) var initialDelay: Double
    public private(set) var repeatInterval: Double
    public private(set) var isHolding = false
    private var pressedAt = 0.0
    private var lastPressAt = 0.0
    private var repeats = 0

    public init(toggle: Bool, initialDelay: Double = 0.5, repeatInterval: Double = 0.09) {
        self.toggle = toggle
        self.initialDelay = initialDelay
        self.repeatInterval = repeatInterval
    }

    public var heldSince: Double? { isHolding ? pressedAt : nil }

    /// A space arrived (a press or an auto-repeat).
    public mutating func space(at t: Double) -> [Event] {
        if toggle {
            if isHolding {
                isHolding = false
                return [.ended(start: pressedAt, end: t)]
            }
            isHolding = true
            pressedAt = t
            return [.began(at: t)]
        }
        defer { lastPressAt = t }
        guard isHolding else {
            isHolding = true
            pressedAt = t
            repeats = 0
            return [.began(at: t)]
        }
        if repeats == 0 {
            initialDelay = t - pressedAt
        } else {
            repeatInterval = 0.7 * repeatInterval + 0.3 * (t - lastPressAt)
        }
        repeats += 1
        return []
    }

    /// Call often (every ~20 ms); reports the release once auto-repeat has stopped.
    public mutating func check(at t: Double) -> [Event] {
        guard !toggle, isHolding else { return [] }
        let limit = repeats == 0 ? initialDelay + 0.15 : repeatInterval * 2.5 + 0.06
        guard t - lastPressAt > limit else { return [] }
        isHolding = false
        // Released somewhere after the last repeat. A tap shorter than the repeat delay is a short breath.
        let end = repeats == 0 ? pressedAt + 0.3 : lastPressAt + repeatInterval / 2
        return [.ended(start: pressedAt, end: end)]
    }
}
