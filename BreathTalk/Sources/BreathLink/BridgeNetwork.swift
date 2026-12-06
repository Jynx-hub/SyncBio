import Foundation
import Network

/// TCP settings both ends share: no Nagle delay (beats are tiny and time-sensitive) and keepalives, so a phone that
/// walks out of Wi-Fi range is noticed within seconds.
private func bridgeParameters() -> NWParameters {
    let tcp = NWProtocolTCP.Options()
    tcp.noDelay = true
    tcp.enableKeepalive = true
    tcp.keepaliveIdle = 5
    tcp.keepaliveInterval = 2
    tcp.keepaliveCount = 3
    return NWParameters(tls: nil, tcp: tcp)
}

/// The Mac's end of the link: listens for the iPhone bridge, advertised over Bonjour as `_breathtalk._tcp`.
///
/// It accepts a few connections at once and tags each with an id. Which one is the phone is the caller's decision
/// (`LiveSource` checks the link code), so a stranger connecting can't push the real phone off. Events arrive on a
/// private queue.
public final class BridgeServer: @unchecked Sendable {
    public static let serviceType = "_breathtalk._tcp"
    public static let defaultPort: UInt16 = 7468

    public typealias ConnectionID = Int

    public enum Event: Sendable {
        case listening(port: UInt16)
        case connected(ConnectionID, peer: String)
        case disconnected(ConnectionID, reason: String)
        case message(ConnectionID, BridgeMessage)
        case failed(String)
    }

    public struct Config: Sendable {
        /// 0 picks a free port.
        public var port: UInt16 = BridgeServer.defaultPort
        /// Only accept connections from this Mac (tests and `fake-bridge` on the same machine). Also skips Bonjour.
        public var loopbackOnly = false
        /// The Bonjour name; empty uses the computer's name, nil doesn't advertise.
        public var serviceName: String? = ""
        /// More connections than this are turned away.
        public var maxConnections = 4

        public init() {}
    }

    private struct Peer {
        var connection: NWConnection
        var buffer = LineBuffer()
    }

    private let config: Config
    private let queue = DispatchQueue(label: "breathtalk.bridge-server")
    private var listener: NWListener?
    private var peers: [ConnectionID: Peer] = [:]
    private var nextID = 1
    private var handler: (@Sendable (Event) -> Void)?

    public init(config: Config = Config()) {
        self.config = config
    }

    public func start(_ handler: @escaping @Sendable (Event) -> Void) throws {
        let parameters = bridgeParameters()
        parameters.allowLocalEndpointReuse = true
        let port = NWEndpoint.Port(rawValue: config.port) ?? .any
        let listener: NWListener
        if config.loopbackOnly {
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
            listener = try NWListener(using: parameters)
        } else {
            listener = try NWListener(using: parameters, on: port)
            if let name = config.serviceName {
                listener.service = NWListener.Service(name: name.isEmpty ? nil : name, type: Self.serviceType)
            }
        }
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            switch state {
            case .ready: self?.handler?(.listening(port: listener?.port?.rawValue ?? 0))
            case .failed(let error): self?.handler?(.failed("\(error)"))
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        queue.sync {
            self.handler = handler
            self.listener = listener
        }
        listener.start(queue: queue)
    }

    public func send(_ message: BridgeMessage, to id: ConnectionID) {
        queue.async {
            self.peers[id]?.connection.send(content: message.encodedLine(), completion: .idempotent)
        }
    }

    /// Sends `message` (if any) and then closes the connection.
    public func close(_ id: ConnectionID, after message: BridgeMessage? = nil) {
        queue.async {
            guard let peer = self.peers.removeValue(forKey: id) else { return }
            if let message {
                peer.connection.send(content: message.encodedLine(), completion: .contentProcessed { _ in peer.connection.cancel() })
            } else {
                peer.connection.cancel()
            }
        }
    }

    /// Safe from any thread, including inside an event handler.
    public func stop() {
        queue.async {
            for peer in self.peers.values { peer.connection.cancel() }
            self.peers.removeAll()
            self.listener?.cancel()
            self.listener = nil
            self.handler = nil
        }
    }

    private func accept(_ incoming: NWConnection) {
        guard peers.count < config.maxConnections else {
            incoming.cancel()
            return
        }
        let id = nextID
        nextID += 1
        peers[id] = Peer(connection: incoming)
        let peer = "\(incoming.endpoint)"
        incoming.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready: if self.peers[id] != nil { self.handler?(.connected(id, peer: peer)) }
            case .failed(let error): self.drop(id, reason: "\(error)")
            default: break
            }
        }
        incoming.start(queue: queue)
        receive(on: id)
    }

    private func receive(on id: ConnectionID) {
        guard let connection = peers[id]?.connection else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self, self.peers[id] != nil else { return }
            if let data, !data.isEmpty, let lines = self.peers[id]?.buffer.append(data) {
                for line in lines {
                    if let message = try? BridgeMessage(line: line) { self.handler?(.message(id, message)) }
                }
            }
            if let error {
                self.drop(id, reason: "\(error)")
            } else if isComplete {
                self.drop(id, reason: "the other end closed the connection")
            } else {
                self.receive(on: id)
            }
        }
    }

    private func drop(_ id: ConnectionID, reason: String) {
        guard let peer = peers.removeValue(forKey: id) else { return }
        peer.connection.cancel()
        handler?(.disconnected(id, reason: reason))
    }
}

/// The phone's end of the link (also used by `breathtalk fake-bridge`): finds the Mac over Bonjour, or at a fixed
/// address, and keeps reconnecting until stopped. Events arrive on a private queue.
public final class BridgeClient: @unchecked Sendable {
    public enum Target: Sendable, Equatable {
        /// Browse Bonjour for `_breathtalk._tcp` and take the first Mac found.
        case discover
        /// A fixed address, for networks that block Bonjour.
        case host(String, port: UInt16)
    }

    public enum Event: Sendable {
        case searching
        case connected(String)
        case disconnected(String)
        case message(BridgeMessage)
    }

    public let target: Target
    public var retryDelay = 2.0
    private let queue = DispatchQueue(label: "breathtalk.bridge-client")
    private var browser: NWBrowser?
    private var connection: NWConnection?
    private var ready = false
    private var stopped = true
    private var buffer = LineBuffer()
    private var handler: (@Sendable (Event) -> Void)?

    public init(target: Target) {
        self.target = target
    }

    public func start(_ handler: @escaping @Sendable (Event) -> Void) {
        queue.async {
            guard self.stopped else { return }
            self.handler = handler
            self.stopped = false
            self.connect()
        }
    }

    /// Sends if connected; dropped otherwise (a beat that can't be delivered now is no use later).
    public func send(_ message: BridgeMessage) {
        queue.async {
            guard self.ready, let connection = self.connection else { return }
            connection.send(content: message.encodedLine(), completion: .idempotent)
        }
    }

    /// Safe from any thread, including inside an event handler.
    public func stop() {
        queue.async {
            self.stopped = true
            self.browser?.cancel()
            self.browser = nil
            self.connection?.cancel()
            self.connection = nil
            self.ready = false
            self.handler = nil
        }
    }

    private func connect() {
        guard !stopped, connection == nil, browser == nil else { return }
        switch target {
        case .host(let host, let port):
            open(.hostPort(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port) ?? .any))
        case .discover:
            browse()
        }
    }

    private func browse() {
        handler?(.searching)
        let browser = NWBrowser(for: .bonjour(type: BridgeServer.serviceType, domain: nil), using: bridgeParameters())
        browser.browseResultsChangedHandler = { [weak self, weak browser] results, _ in
            guard let self, let browser, self.browser === browser, let found = results.first else { return }
            self.browser = nil
            browser.cancel()
            self.open(found.endpoint)
        }
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            guard let self, let browser, self.browser === browser, case .failed(let error) = state else { return }
            self.browser = nil
            browser.cancel()
            self.handler?(.disconnected("can't browse for the Mac: \(error)"))
            self.retry()
        }
        self.browser = browser
        browser.start(queue: queue)
    }

    private func open(_ endpoint: NWEndpoint) {
        let connection = NWConnection(to: endpoint, using: bridgeParameters())
        self.connection = connection
        buffer = LineBuffer()
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, self.connection === connection else { return }
            switch state {
            case .ready:
                self.ready = true
                self.handler?(.connected("\(endpoint)"))
            case .waiting(let error), .failed(let error):
                // Waiting is usually "connection refused": the Mac isn't listening yet. Retry on our own schedule.
                self.drop(connection, reason: "\(error)")
            default:
                break
            }
        }
        connection.start(queue: queue)
        receive(on: connection)
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self, self.connection === connection else { return }
            if let data, !data.isEmpty {
                for line in self.buffer.append(data) {
                    if let message = try? BridgeMessage(line: line) { self.handler?(.message(message)) }
                }
            }
            if let error {
                self.drop(connection, reason: "\(error)")
            } else if isComplete {
                self.drop(connection, reason: "the Mac closed the connection")
            } else {
                self.receive(on: connection)
            }
        }
    }

    private func drop(_ dropped: NWConnection, reason: String) {
        guard connection === dropped else { return }
        connection = nil
        dropped.cancel()
        if ready { handler?(.disconnected(reason)) }
        ready = false
        retry()
    }

    private func retry() {
        queue.asyncAfter(deadline: .now() + retryDelay) { [weak self] in self?.connect() }
    }
}
