import Foundation

/// Enforces a displayed preview before any confirmed output can be spoken.
/// Only a fresh, unstarted menu may be armed.
public struct ContextSession: Sendable {
    public enum Outcome: Equatable, Sendable { case pending, preview(String), speak(String), end }
    public let menuID: String
    private var preview: String?
    public init?(state: ReplyState) {
        guard state.phase == "ready", state.pattern.isEmpty, state.candidate == nil,
              let id = state.menu_id, !id.isEmpty, let cards = state.responses, !cards.isEmpty else { return nil }
        menuID = id
    }
    public mutating func receive(_ reply: ReplyState, symbol: String, reliable: Bool) -> Outcome {
        guard reply.menu_id == menuID else { preview = nil; return .end }
        if let confirmed = reply.confirmedText {
            defer { preview = nil }
            guard reliable, symbol == ".", confirmed == preview else { return .end }
            return .speak(confirmed)
        }
        if ["expired", "cancelled", "completed", "inactive"].contains(reply.phase) {
            preview = nil; return .end
        }
        if reliable, reply.event == "candidate_ready", let candidate = reply.candidate {
            preview = candidate; return .preview(candidate)
        }
        preview = nil
        return .pending
    }
}
