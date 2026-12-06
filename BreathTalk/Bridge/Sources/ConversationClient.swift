import Foundation
import BreathCore

/// The Conversation tab's calls to the reply server on the Mac (breathcode, started with `--phone-host <tailnet IP>`):
/// `POST /hear` with the recording or the typed question, `GET /conversation`, `POST /pick`, `POST /cancel`.
/// Plain HTTP over Tailscale; the OpenAI key never comes to the phone. Nothing is retried: a lost pick must not repeat.
struct ConversationClient: Sendable {
    enum Failure: LocalizedError {
        case unreachable
        case transport(String)
        case http(Int, String?)
        case invalidReply

        var errorDescription: String? {
            switch self {
            case .unreachable: "Can't reach the reply server"
            case .transport(let detail): "Can't reach the reply server (\(detail))"
            case .http(let status, let message): "The reply server said \(status)\(message.map { ": \($0)" } ?? "")"
            case .invalidReply: "The reply server sent something this app can't read"
            }
        }
    }

    static let defaultAddress = "100.81.217.63:8765"
    let base: URL

    /// "host", "host:port" or "http://host:port"; port 8765 if none. Nil if it can't be a URL.
    init?(address: String) {
        var text = address.trimmingCharacters(in: .whitespaces)
        if text.isEmpty { return nil }
        if !text.contains("://") { text = "http://" + text }
        guard var parts = URLComponents(string: text), let host = parts.host, !host.isEmpty else { return nil }
        if parts.port == nil { parts.port = 8765 }
        parts.path = ""
        guard let url = parts.url else { return nil }
        base = url
    }

    func hear(audio: Data, contentType: String) async throws -> ConversationExchange {
        try await send("hear", body: audio, contentType: contentType, timeout: 30)
    }

    func hear(text: String) async throws -> ConversationExchange {
        try await send("hear", body: try JSONSerialization.data(withJSONObject: ["transcript": text]), timeout: 10)
    }

    func poll() async throws -> ConversationExchange {
        try await send("conversation", body: nil, timeout: 4)
    }

    /// The tap fallback. A 409 (already picked) comes back as the exchange's `picked`.
    func pick(exchangeID: String, slot: Int) async throws -> ConversationExchange {
        let body = try JSONSerialization.data(withJSONObject: ["exchange_id": exchangeID, "slot": slot])
        return try await send("pick", body: body, timeout: 6, accept: [200, 409])
    }

    /// Closes the cards' menu on the server, so a stray breath can't pick one.
    func cancel(menuID: String) async {
        guard let body = try? JSONSerialization.data(withJSONObject: ["menu_id": menuID]) else { return }
        _ = try? await raw("cancel", body: body, contentType: "application/json", timeout: 4)
    }

    private func send(_ path: String, body: Data?, contentType: String = "application/json", timeout: TimeInterval,
                      accept: Set<Int> = [200]) async throws -> ConversationExchange {
        let (data, status) = try await raw(path, body: body, contentType: contentType, timeout: timeout)
        guard accept.contains(status) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw Failure.http(status, message)
        }
        do {
            return try JSONDecoder().decode(ConversationExchange.self, from: data)
        } catch {
            throw Failure.invalidReply
        }
    }

    private func raw(_ path: String, body: Data?, contentType: String, timeout: TimeInterval) async throws -> (Data, Int) {
        var request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: timeout)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw Failure.invalidReply }
            return (data, http.statusCode)
        } catch let failure as Failure {
            throw failure
        } catch {
            let ns = error as NSError
            throw Failure.transport("\(ns.domain) \(ns.code): \(ns.localizedDescription)")
        }
    }
}
