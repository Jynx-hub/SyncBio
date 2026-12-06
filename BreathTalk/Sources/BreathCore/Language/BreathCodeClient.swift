import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct ReplyState: Codable, Sendable, Equatable {
    public struct Card: Codable, Sendable, Equatable {
        public let code: String
        public let text: String
        public init(code: String, text: String) { self.code = code; self.text = text }
    }
    public let event: String
    public let phase: String
    public let menu_id: String?
    public let pattern: String
    public let candidate: String?
    public let selected: String?
    public let responses: [Card]?
    /// What the caregiver said, when the menu came from `/suggest` or `/listen`.
    public let transcript: String?

    public init(event: String, phase: String, menu_id: String?, pattern: String = "", candidate: String? = nil,
                selected: String? = nil, responses: [Card]? = nil, transcript: String? = nil) {
        self.event = event
        self.phase = phase
        self.menu_id = menu_id
        self.pattern = pattern
        self.candidate = candidate
        self.selected = selected
        self.responses = responses
        self.transcript = transcript
    }
    /// The menu is still taking breaths.
    public var isOpen: Bool { ["ready", "receiving", "confirm"].contains(phase) }
    public var confirmedText: String? {
        event == "confirmed" && phase == "completed" ? selected : nil
    }
}

/// Explicit, serialized host calls to the existing Python loopback service.
/// No retries: a lost response must not be replayed as a speech event.
public actor BreathCodeClient {
    public enum ClientError: Error { case busy, http(Int), invalidReply }
    private let base: URL
    private let session: URLSession
    private var busy = false
    public init(port: UInt16 = 8765) {
        base = URL(string: "http://127.0.0.1:\(port)/")!
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        config.timeoutIntervalForResource = 5
        config.httpShouldSetCookies = false
        session = URLSession(configuration: config)
    }
    private func request<T: Encodable & Sendable>(_ path: String, body: T, expectedMenu: String? = nil) async throws -> ReplyState {
        guard !busy else { throw ClientError.busy }
        busy = true
        defer { busy = false }
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw ClientError.invalidReply }
        guard response.statusCode == 200 else { throw ClientError.http(response.statusCode) }
        let result = try JSONDecoder().decode(ReplyState.self, from: data)
        if let expectedMenu, result.menu_id != expectedMenu { throw ClientError.invalidReply }
        return result
    }
    public func state() async throws -> ReplyState {
        guard !busy else { throw ClientError.busy }
        busy = true
        defer { busy = false }
        let (data, response) = try await session.data(from: base.appendingPathComponent("state"))
        guard let response = response as? HTTPURLResponse else { throw ClientError.invalidReply }
        guard response.statusCode == 200 else { throw ClientError.http(response.statusCode) }
        return try JSONDecoder().decode(ReplyState.self, from: data)
    }
    private struct Menu: Encodable, Sendable { let responses: [String] }
    private struct Symbol: Encodable, Sendable { let menu_id: String; let event_id: String; let symbol: String; let uncertain: Bool; let signal_ok: Bool }
    private struct Cancel: Encodable, Sendable { let menu_id: String }
    public func openOfflineMenu(_ responses: [String]) async throws -> ReplyState {
        try await request("menu", body: Menu(responses: responses))
    }
    public func feed(menuID: String, eventID: String = UUID().uuidString, symbol: String, uncertain: Bool, signalOK: Bool) async throws -> ReplyState {
        guard [".", "-"].contains(symbol) else { throw ClientError.invalidReply }
        return try await request("symbol", body: Symbol(menu_id: menuID, event_id: eventID, symbol: symbol, uncertain: uncertain, signal_ok: signalOK), expectedMenu: menuID)
    }
    public func cancel(menuID: String) async throws -> ReplyState {
        try await request("cancel", body: Cancel(menu_id: menuID), expectedMenu: menuID)
    }
}
