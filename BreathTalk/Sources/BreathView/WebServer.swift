import Foundation
import Network

/// The first lines of an HTTP request: just enough for the four routes.
public enum HTTPRequest {
    public enum Parse: Equatable {
        /// The headers haven't all arrived.
        case incomplete
        /// The headers ran past `maxHeaderBytes`.
        case tooLarge
        case malformed
        case request(method: String, path: String, host: String?)
    }

    public static let maxHeaderBytes = 8192

    public static func parse(_ data: Data) -> Parse {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > maxHeaderBytes ? .tooLarge : .incomplete
        }
        guard end.lowerBound <= maxHeaderBytes else { return .tooLarge }
        guard let head = String(data: data[data.startIndex..<end.lowerBound], encoding: .utf8) else { return .malformed }
        let lines = head.components(separatedBy: "\r\n")
        let parts = lines[0].split(separator: " ")
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1.") else { return .malformed }
        var host: String?
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            if line[..<colon].lowercased() == "host" {
                host = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            }
        }
        return .request(method: String(parts[0]), path: String(parts[1]), host: host)
    }

    /// A header's value from complete request headers (case-insensitive name), or nil.
    public static func header(_ name: String, in data: Data) -> String? {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: data[data.startIndex..<end.lowerBound], encoding: .utf8) else { return nil }
        for line in head.components(separatedBy: "\r\n").dropFirst() {
            guard let colon = line.firstIndex(of: ":"), line[..<colon].lowercased() == name.lowercased() else { continue }
            return line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return nil
    }
}

/// What the server answers.
public enum WebRoute: Equatable {
    /// `GET /`: the page.
    case page
    /// `GET /events`: the SSE stream.
    case events
    /// `GET /state`: the current snapshot as JSON.
    case state
    /// `POST /go`: the Go button (starts the wave game without a deep breath).
    case go
    case notFound
    case methodNotAllowed
    /// A Host header that isn't this Mac: refused, so a web page that rebinds its own name to 127.0.0.1 can't read
    /// the session.
    case forbidden

    public static func route(method: String, path: String, host: String?, origin: String? = nil) -> WebRoute {
        guard let host, isLocal(host) else { return .forbidden }
        let bare = path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? path
        if bare == "/go" {
            guard method == "POST" else { return .methodNotAllowed }
            // Browsers send Origin with a POST: another site's page posting a form here is refused.
            if let origin, !isLocalOrigin(origin) { return .forbidden }
            return .go
        }
        guard ["/", "/events", "/state"].contains(bare) else { return .notFound }
        guard method == "GET" || method == "HEAD" else { return .methodNotAllowed }
        switch bare {
        case "/": return .page
        case "/events": return .events
        default: return .state
        }
    }

    /// `http://localhost:7470` and the like; "null" (a sandboxed or file page) is not local.
    static func isLocalOrigin(_ origin: String) -> Bool {
        guard let url = URL(string: origin), url.scheme == "http", let host = url.host else { return false }
        return isLocal(host.contains(":") ? "[\(host)]" : host)
    }

    static func isLocal(_ host: String) -> Bool {
        var name = host.lowercased()
        if name.hasPrefix("[") {
            name = String(name.dropFirst().prefix { $0 != "]" })
        } else if let colon = name.lastIndex(of: ":") {
            name = String(name[..<colon])
        }
        return ["localhost", "127.0.0.1", "::1"].contains(name)
    }
}

enum HTTPResponse {
    static func make(_ status: Int, _ reason: String, type: String, body: Data, head: Bool = false) -> Data {
        var data = Data(("HTTP/1.1 \(status) \(reason)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\n"
                         + "Cache-Control: no-store\r\nConnection: close\r\n\r\n").utf8)
        if !head { data.append(body) }
        return data
    }

    static let streamHead = Data(("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\n"
                                  + "Connection: keep-alive\r\n\r\n").utf8)
}

/// Serves the live page on this Mac only (127.0.0.1): the page, its event stream, and the current state as JSON.
///
/// Every new stream gets the latest snapshot first, then each published message. A page that falls too far behind
/// (more than `maxQueued` sends in flight) is dropped; the browser reconnects on its own and gets a fresh snapshot.
public final class WebServer: @unchecked Sendable {
    public static let defaultPort: UInt16 = 7470

    public enum StartError: Error, CustomStringConvertible {
        case failed(String)
        public var description: String {
            switch self { case .failed(let reason): "can't serve the live page: \(reason)" }
        }
    }

    private struct Stream {
        var connection: NWConnection
        var queued = 0
    }

    public var maxQueued = 64
    public var maxConnections = 16
    public var heartbeatSeconds = 15.0
    /// Called (on the server's queue) for each `POST /go`. Set before `start`; without it `/go` is 404.
    public var onGo: (@Sendable () -> Void)?

    private let page: Data
    private let queue = DispatchQueue(label: "breathtalk.web-server")
    private var listener: NWListener?
    private var heartbeat: DispatchSourceTimer?
    /// Connections still sending their request, and finished responses still going out.
    private var pending: [Int: NWConnection] = [:]
    private var streams: [Int: Stream] = [:]
    private var nextID = 1
    private var snapshot: LiveViewMessage?
    private var sawStream = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(page: String) {
        self.page = Data(page.utf8)
    }

    /// Listens on `port`, or on any free port if that one is taken. Returns the port.
    public func start(port: UInt16 = WebServer.defaultPort) async throws -> UInt16 {
        do {
            return try await listen(port)
        } catch where port != 0 {
            return try await listen(0)
        }
    }

    private func listen(_ port: UInt16) async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = false
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port) ?? .any)
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        let bound: UInt16 = try await withCheckedThrowingContinuation { continuation in
            // Runs on the queue; cleared after the first answer, so the continuation resumes once.
            listener.stateUpdateHandler = { [weak listener] state in
                switch state {
                case .ready:
                    listener?.stateUpdateHandler = nil
                    continuation.resume(returning: listener?.port?.rawValue ?? port)
                case .failed(let error), .waiting(let error):
                    listener?.stateUpdateHandler = nil
                    listener?.cancel()
                    continuation.resume(throwing: StartError.failed("\(error)"))
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
        queue.sync {
            self.listener = listener
            startHeartbeat()
        }
        return bound
    }

    /// Sends `message` to every open stream and, if given, makes `snapshot` what new pages get first.
    public func publish(_ message: LiveViewMessage?, snapshot: LiveViewMessage? = nil) {
        queue.async {
            if let snapshot { self.snapshot = snapshot }
            guard let message else { return }
            let data = message.sse
            for id in self.streams.keys { self.send(data, to: id) }
        }
    }

    /// Returns once a page has opened the event stream (at once if one already has).
    public func waitForClient() async {
        await withCheckedContinuation { continuation in
            queue.async {
                if self.sawStream || self.listener == nil { continuation.resume() } else { self.waiters.append(continuation) }
            }
        }
    }

    /// Open event streams.
    public var streamCount: Int { queue.sync { streams.count } }

    public func stop() {
        queue.sync {
            heartbeat?.cancel()
            heartbeat = nil
            for stream in streams.values { stream.connection.cancel() }
            for connection in pending.values { connection.cancel() }
            streams.removeAll()
            pending.removeAll()
            listener?.cancel()
            listener = nil
            for waiter in waiters { waiter.resume() }
            waiters.removeAll()
        }
    }

    // MARK: - On the queue

    private func startHeartbeat() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + heartbeatSeconds, repeating: heartbeatSeconds)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            for id in self.streams.keys { self.send(SSE.ping, to: id) }
        }
        timer.resume()
        heartbeat = timer
    }

    private func accept(_ connection: NWConnection) {
        guard pending.count + streams.count < maxConnections else {
            connection.cancel()
            return
        }
        let id = nextID
        nextID += 1
        pending[id] = connection
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.drop(id)
            default: break
            }
        }
        connection.start(queue: queue)
        read(id, connection, buffer: Data())
    }

    private func read(_ id: Int, _ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self, self.pending[id] != nil else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            switch HTTPRequest.parse(buffer) {
            case .incomplete:
                if isComplete || error != nil { self.drop(id) } else { self.read(id, connection, buffer: buffer) }
            case .tooLarge:
                self.respond(id, connection, HTTPResponse.make(431, "Request Header Fields Too Large", type: "text/plain", body: Data("headers too large\n".utf8)))
            case .malformed:
                self.respond(id, connection, HTTPResponse.make(400, "Bad Request", type: "text/plain", body: Data("bad request\n".utf8)))
            case .request(let method, let path, let host):
                let route = WebRoute.route(method: method, path: path, host: host,
                                           origin: HTTPRequest.header("origin", in: buffer))
                self.serve(id, connection, route, head: method == "HEAD")
            }
        }
    }

    private func serve(_ id: Int, _ connection: NWConnection, _ route: WebRoute, head: Bool) {
        switch route {
        case .page:
            respond(id, connection, HTTPResponse.make(200, "OK", type: "text/html; charset=utf-8", body: page, head: head))
        case .state:
            let body = snapshot?.json ?? Data("{}".utf8)
            respond(id, connection, HTTPResponse.make(200, "OK", type: "application/json", body: body, head: head))
        case .events:
            pending[id] = nil
            streams[id] = Stream(connection: connection)
            var first = HTTPResponse.streamHead
            first.append(SSE.retry)
            if let snapshot { first.append(snapshot.sse) }
            send(first, to: id)
            watchForClose(id, connection)
            sawStream = true
            for waiter in waiters { waiter.resume() }
            waiters.removeAll()
        case .go:
            guard let onGo else { return serve(id, connection, .notFound, head: head) }
            onGo()
            respond(id, connection, HTTPResponse.make(200, "OK", type: "text/plain", body: Data("go\n".utf8)))
        case .notFound:
            respond(id, connection, HTTPResponse.make(404, "Not Found", type: "text/plain", body: Data("not found\n".utf8)))
        case .methodNotAllowed:
            respond(id, connection, HTTPResponse.make(405, "Method Not Allowed", type: "text/plain", body: Data("GET only (POST for /go)\n".utf8)))
        case .forbidden:
            respond(id, connection, HTTPResponse.make(403, "Forbidden", type: "text/plain", body: Data("open it as http://localhost\n".utf8)))
        }
    }

    private func respond(_ id: Int, _ connection: NWConnection, _ data: Data) {
        connection.send(content: data, completion: .contentProcessed { [weak self] _ in
            connection.cancel()
            self?.pending[id] = nil
        })
    }

    /// A browser sends nothing after the request, so a read that ends means the page went away.
    private func watchForClose(_ id: Int, _ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { [weak self] _, _, isComplete, error in
            guard let self, self.streams[id] != nil else { return }
            if isComplete || error != nil { self.drop(id) } else { self.watchForClose(id, connection) }
        }
    }

    private func send(_ data: Data, to id: Int) {
        guard var stream = streams[id] else { return }
        guard stream.queued < maxQueued else {
            drop(id)
            return
        }
        stream.queued += 1
        streams[id] = stream
        stream.connection.send(content: data, completion: .contentProcessed { [weak self] error in
            guard let self, var stream = self.streams[id] else { return }
            if error != nil {
                self.drop(id)
                return
            }
            stream.queued -= 1
            self.streams[id] = stream
        })
    }

    private func drop(_ id: Int) {
        if let stream = streams.removeValue(forKey: id) { stream.connection.cancel() }
        if let connection = pending.removeValue(forKey: id) { connection.cancel() }
    }
}
