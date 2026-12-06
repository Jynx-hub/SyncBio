import Foundation

/// How the wave game's choices are picked.
public enum SelectMode: String, Sendable, Equatable, CaseIterable {
    /// Each choice has its own line of short and long breaths (the classic game).
    case code
    /// The choices light up one at a time on a steady timer, and one breath of any length picks the lit one. It needs
    /// only breath detection, not the short/long split that a loose band gets wrong.
    case scan
    /// A steady beat; in each beat you breathe or hold, and the options whose code doesn't match are crossed off until
    /// one is left (`CrossOffGame.swift`). Like scan it needs only breath detection.
    case crossoff
}

/// The scanning highlight: one of `count` options is lit, and it steps to the next every `dwell` seconds, wrapping
/// around. It holds still while a breath may be forming, so a breath the detector reports seconds later can't watch
/// the highlight move out from under it, and it remembers when each option was lit, so a breath is looked up at the
/// moment it started, not when it was reported.
///
/// Each option is lit over the half-open interval `[from, from + dwell)`: a lookup exactly on a step picks the newly
/// lit option.
public struct ScanCursor: Sendable, Equatable {
    public struct Segment: Sendable, Equatable {
        public var index: Int
        public var from: Double
    }

    public let count: Int
    public var dwell: Double
    /// When these options appeared; lookups before it find nothing (the tail of an earlier breath).
    public let shownAt: Double
    public private(set) var lit = 0
    /// Where the dwell of the lit option counts from: when it lit, pushed on by holds.
    public private(set) var litSince: Double
    /// Steps taken since the options appeared.
    public private(set) var steps = 0
    /// When each option lit, oldest first (the last few cycles only).
    public private(set) var history: [Segment]
    private var updatedAt: Double
    /// When the current hold began, if the highlight is holding.
    public private(set) var heldAt: Double?

    public init(count: Int, dwell: Double, now: Double) {
        self.count = max(1, count)
        self.dwell = max(0.1, dwell)
        shownAt = now
        litSince = now
        updatedAt = now
        history = [Segment(index: 0, from: now)]
    }

    /// Moves the highlight on to `now`. While `hold` is set it stays on the lit option, and once the hold ends that
    /// option gets the rest of its dwell from where the hold began.
    public mutating func advance(to now: Double, hold: Bool) {
        guard now > updatedAt else { return }
        if hold {
            if heldAt == nil {
                // Runs on to `now` first: the hold is only known from here (ticks come often, so it barely matters).
                advance(to: now, hold: false)
                heldAt = now
            }
            updatedAt = now
            return
        }
        if let held = heldAt {
            // The hold (to its last held update) doesn't count against the lit option.
            litSince += updatedAt - held
            heldAt = nil
        }
        while count > 1, now - litSince >= dwell {
            litSince += dwell
            lit = (lit + 1) % count
            steps += 1
            history.append(Segment(index: lit, from: litSince))
        }
        if history.count > 4 * count { history.removeFirst(history.count - 4 * count) }
        updatedAt = now
    }

    /// The option lit at `time`, or nil if the options hadn't appeared yet. A time past the last update is worked out
    /// as if nothing held in between, so the answer doesn't depend on how often the clock ticked.
    public func option(at time: Double) -> Int? {
        guard time >= shownAt else { return nil }
        if time > updatedAt, heldAt == nil {
            var ahead = self
            ahead.advance(to: time, hold: false)
            return ahead.option(at: time)
        }
        return history.last(where: { $0.from <= time })?.index ?? history.first?.index
    }

    /// Seconds until the highlight steps on (the full dwell left while holding).
    public func stepRemaining(at now: Double) -> Double {
        let since = heldAt.map { $0 - litSince } ?? (now - litSince)
        return max(0, dwell - since)
    }

    /// Seconds until `target` steps have been taken since the options appeared, holds aside; 0 once they have.
    public func remaining(untilSteps target: Int, at now: Double) -> Double {
        guard steps < target else { return 0 }
        return stepRemaining(at: now) + Double(target - steps - 1) * dwell
    }

    /// How far through its dwell the lit option is, 0…1.
    public func fraction(at now: Double) -> Double {
        min(1, max(0, 1 - stepRemaining(at: now) / dwell))
    }

    /// The two options scanned after the ball reaches a reply: say it (a short breath to the reply server) or go back
    /// (a long one).
    public static let confirmLabels = ["Say it", "Back"]
}
