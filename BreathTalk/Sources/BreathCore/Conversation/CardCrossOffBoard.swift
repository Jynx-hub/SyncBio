import Foundation

/// What the Conversation tab's cross-off panel shows: each card's code, when each card was crossed off (so its row
/// fades), the beats read so far and the final pick. It fills itself from a `CardCrossOff` round's state and outlives
/// the round, so the screen can keep showing the pick after the round ends.
///
/// Times are seconds on any one clock the caller keeps to (the phone uses `Date().timeIntervalSinceReferenceDate`).
public struct CardCrossOffBoard: Sendable, Equatable {
    /// How long a crossed-off card takes to fade out.
    public static let fadeSeconds = 0.4

    public private(set) var assignments: [CardCodes.Assignment] = []
    /// Card slot → when it was crossed off. A card in play has no entry.
    public private(set) var crossedAt: [Int: Double] = [:]
    /// The beats read so far, and the beats a code takes.
    public private(set) var inputs: [BeatSymbol] = []
    public private(set) var beatCount = 0
    /// The picked card's slot, and how it was picked ("breathhold" or "tap").
    public private(set) var pickedSlot: Int?
    public private(set) var pickedVia: String?

    public init() {}

    public var crossedOff: Set<Int> { Set(crossedAt.keys) }

    /// The code shown on a card ("B·H"), or nil for a card with no code (a repeat, or a fifth).
    public func label(slot: Int) -> String? { assignments.first { $0.slot == slot }?.label }

    /// Follows the round. New cards start a fresh board; a card that drops out of play is stamped `time`, and one that
    /// comes back (a Reset, or "no card has that code") loses its stamp. Once a card is picked the board holds still.
    public mutating func observe(_ assignments: [CardCodes.Assignment], state: CardCrossOff.State, at time: Double) {
        if assignments != self.assignments {
            self = CardCrossOffBoard()
            self.assignments = assignments
        }
        guard pickedSlot == nil else { return }
        inputs = state.inputs
        beatCount = state.beatCount
        for slot in assignments.map(\.slot) {
            if !state.started || state.live.contains(slot) {
                crossedAt[slot] = nil
            } else if crossedAt[slot] == nil {
                crossedAt[slot] = time
            }
        }
    }

    /// The pick. The first one wins (a later one returns false), and every other coded card is crossed off so it
    /// fades. A card with no code (a fifth, by tap) can be picked too. `via` is "breathhold" or "tap".
    @discardableResult
    public mutating func pick(slot: Int, via: String, at time: Double) -> Bool {
        guard pickedSlot == nil else { return false }
        pickedSlot = slot
        pickedVia = via
        // A breath / hold pick read the whole code (the round clears its beats as it picks), so the strip shows it.
        if via == "breathhold", let code = assignments.first(where: { $0.slot == slot })?.code { inputs = code }
        crossedAt[slot] = nil
        for other in assignments.map(\.slot) where other != slot && crossedAt[other] == nil {
            crossedAt[other] = time
        }
        return true
    }

    /// 0 while the card is in play (or picked), rising to 1 over `fadeSeconds` after it was crossed off.
    public func fade(_ slot: Int, at time: Double) -> Double {
        guard slot != pickedSlot, let crossed = crossedAt[slot] else { return 0 }
        return min(1, max(0, (time - crossed) / Self.fadeSeconds))
    }
}
