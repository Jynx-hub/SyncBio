import Foundation

/// Local routing gate. A contextual menu must be explicitly armed at a clean
/// Morse boundary. Never forward a symbol from an abandoned menu to Morse.
public struct ModeRouter: Sendable {
    public enum Mode: Equatable, Sendable { case morse, contextual(String), draining }
    public enum Destination: Equatable, Sendable { case morse, contextual(String), discard }
    public private(set) var mode: Mode = .morse
    public init() {}

    @discardableResult
    public mutating func arm(menuID: String, morseIdle: Bool, breathPending: Bool) -> Bool {
        guard mode == .morse, !menuID.isEmpty, morseIdle, !breathPending else { return false }
        mode = .contextual(menuID)
        return true
    }
    public func destination() -> Destination {
        switch mode {
        case .morse: return .morse
        case .contextual(let id): return .contextual(id)
        case .draining: return .discard
        }
    }
    /// A confirmed reply, cancellation, quality/source failure or transport
    /// error requires an explicit return to Morse, not implicit replay.
    public mutating func end(menuID: String) {
        guard case .contextual(let active) = mode, active == menuID else { return }
        mode = .draining
    }
    @discardableResult
    public mutating func resumeMorse(breathPending: Bool) -> Bool {
        guard mode == .draining, !breathPending else { return false }
        mode = .morse
        return true
    }
}
