import Foundation

/// A single-use SDK token: good for exactly one `registerUser` on the phone, for a few minutes.
public struct SensorBioToken: Sendable, Equatable {
    public var sdkToken: String
    public var organizationId: String
    public var expiresInSeconds: Int?

    public init(sdkToken: String, organizationId: String, expiresInSeconds: Int? = nil) {
        self.sdkToken = sdkToken
        self.organizationId = organizationId
        self.expiresInSeconds = expiresInSeconds
    }
}

/// Exchanges the organization's SDK key (`sbsk_…`) for a single-use token at `POST /sdk/v1/token`, so the key stays on
/// the Mac and only the token goes to the phone (SDK_INTERFACE.md §4.1 and §5). The API needs HTTP/2, which
/// URLSession negotiates by itself over TLS.
public struct TokenMinter: Sendable {
    public static let productionURL = URL(string: "https://api.sensorbio.com/sdk/v1/token")!

    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public enum MintError: Error, Equatable, CustomStringConvertible {
        case http(status: Int, detail: String?)
        case badResponse(String)

        public var description: String {
            switch self {
            case .http(let status, let detail):
                let why = switch status {
                case 401: "the SDK key was rejected; check that it was copied whole and hasn't been revoked or expired"
                case 403: "the organization has no usable SDK key; create one on the portal's SDK Keys page"
                case 400: "the request was refused as invalid"
                case 464: "the request went over HTTP/1; the API needs HTTP/2 (a proxy may be forcing HTTP/1)"
                case 500...: "Sensor Bio's server failed; try again"
                default: "unexpected response"
                }
                return "token request failed (HTTP \(status)): \(why)" + (detail.map { ". Server says: \($0)" } ?? "")
            case .badResponse(let why):
                return "token request returned something unexpected: \(why)"
            }
        }
    }

    public let url: URL
    private let sdkKey: String
    private let transport: Transport

    public init(sdkKey: String, url: URL = productionURL,
                transport: @escaping Transport = { try await URLSession.shared.data(for: $0) }) {
        self.sdkKey = sdkKey
        self.url = url
        self.transport = transport
    }

    /// Mints one token with the default 5-minute lifetime. Each call is a fresh token; never cache one.
    public func mint() async throws -> SensorBioToken {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("SDKKey \(sdkKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)

        let (data, response) = try await transport(request)
        guard let http = response as? HTTPURLResponse else { throw MintError.badResponse("not an HTTP response") }
        guard (200..<300).contains(http.statusCode) else {
            let problem = try? JSONDecoder().decode(Problem.self, from: data)
            throw MintError.http(status: http.statusCode, detail: problem?.detail ?? problem?.title)
        }
        guard let body = try? JSONDecoder().decode(Body.self, from: data) else {
            throw MintError.badResponse("no sdk_token and organization_id in the reply")
        }
        return SensorBioToken(sdkToken: body.sdk_token, organizationId: body.organization_id,
                              expiresInSeconds: body.expires_in_seconds)
    }

    private struct Body: Decodable {
        var sdk_token: String
        var organization_id: String
        var expires_in_seconds: Int?
    }

    private struct Problem: Decodable {
        var title: String?
        var detail: String?
    }
}

/// Finds the SDK key: the `SENSORBIO_SDK_KEY` environment variable first, then a `.env` file.
public enum SDKKey {
    public static let variable = "SENSORBIO_SDK_KEY"

    public static func load(environment: [String: String] = ProcessInfo.processInfo.environment, envFile: URL) -> String? {
        if let key = environment[variable].map(trimmed), !key.isEmpty { return key }
        guard let text = try? String(contentsOf: envFile, encoding: .utf8) else { return nil }
        return DotEnv.parse(text)[variable].map(trimmed).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Reads `KEY=value` lines: `#` comments, an optional `export ` prefix, and single or double quotes around the value.
public enum DotEnv {
    public static func parse(_ text: String) -> [String: String] {
        var values: [String: String] = [:]
        for raw in text.split(whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            if line.hasPrefix("export ") { line = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces) }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let quote = value.first, quote == "\"" || quote == "'", value.last == quote {
                value = String(value.dropFirst().dropLast())
            } else if let hash = value.range(of: " #") {
                value = value[..<hash.lowerBound].trimmingCharacters(in: .whitespaces)
            }
            if !key.isEmpty { values[key] = value }
        }
        return values
    }
}
