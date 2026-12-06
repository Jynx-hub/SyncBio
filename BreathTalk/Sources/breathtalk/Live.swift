import Darwin
import Foundation
import BreathCore
import BreathLink

extension LiveSource: StatusReporting {}

/// `breathtalk live`, `fake-bridge` and `token`: the Mac's side of the live band.
enum LiveCommands {
    /// The SDK key, from the environment or a `.env` file. Never printed.
    static func sdkKey(_ options: inout Options) -> (key: String?, file: URL) {
        let file = URL(fileURLWithPath: options.string("env") ?? ".env")
        return (SDKKey.load(envFile: file), file)
    }

    static func port(_ options: inout Options) throws -> UInt16 {
        let value = try options.int("port") ?? Int(BridgeServer.defaultPort)
        guard (1...65_535).contains(value) else { throw CLIError("--port must be 1–65535") }
        return UInt16(value)
    }

    /// The link code: `--code`, or the one saved for this Mac.
    static func linkCode(_ options: inout Options) throws -> String {
        if let code = options.string("code") {
            guard code.count == 6, code.allSatisfy(\.isNumber) else { throw CLIError("--code is the 6-digit link code") }
            return code
        }
        return try LinkCode.loadOrCreate()
    }

    /// The source for `breathtalk live`. Its first notices say whether the phone can sign in through this Mac.
    static func liveSource(_ options: inout Options) throws -> LiveSource {
        var config = LiveSource.Config()
        config.server.port = try port(&options)
        // The server reuses its endpoint, so a run still going would share the port silently: refuse instead.
        if config.server.port != 0, let holder = PortCheck.holder(of: config.server.port) {
            throw CLIError(PortCheck.inUseMessage(port: config.server.port, holder: holder))
        }
        config.server.loopbackOnly = options.flag("local")
        config.linkCode = try linkCode(&options)
        let recordDirectory = options.string("record-dir") ?? "sessions"
        if !options.flag("no-record") { config.recordDirectory = URL(fileURLWithPath: recordDirectory) }
        if !config.server.loopbackOnly, let address = localAddresses().first {
            config.addressHint = config.server.port == BridgeServer.defaultPort ? address : "\(address):\(config.server.port)"
        }

        let (key, file) = sdkKey(&options)
        let provider: LiveSource.TokenProvider? = key.map { key in
            let minter = TokenMinter(sdkKey: key)
            return { try await minter.mint() }
        }
        let source = LiveSource(config: config, tokenProvider: provider)
        for line in keyIntro(key, file: file) { source.announce(line) }
        return source
    }

    /// Relays Ryan's reply menus to the phone's Word Waves game and its breaths back (`ReplyRelay`). Breaths reach the
    /// server in the order the phone sent them.
    static func replyRelay(for source: LiveSource) -> ReplyRelay {
        let relay = ReplyRelay(send: { source.sendReply($0) }, isLinked: { source.isPhoneLinked },
                               note: { source.announce($0) })
        let (breaths, continuation) = AsyncStream<LiveSource.ReplySymbol>.makeStream()
        source.onReplySymbol { continuation.yield($0) }
        Task {
            await relay.start()
            for await breath in breaths {
                await relay.feed(menuID: breath.menuID, eventID: breath.eventID, symbol: breath.symbol,
                                 uncertain: breath.uncertain, signalOK: breath.signalOK)
            }
        }
        return relay
    }

    /// The first notices: whether the phone can sign in through this Mac. The key itself is never shown.
    static func keyIntro(_ key: String?, file: URL) -> [String] {
        guard let key else { return ["no SDK key (\(SDKKey.variable) in \(file.path)); a phone that's already signed in still works"] }
        var intro: [String] = []
        if !key.hasPrefix("sbsk_") { intro.append("warning: the SDK key doesn't start with sbsk_; is it the right value?") }
        intro.append("SDK key found; the phone can sign in through this Mac")
        return intro
    }

    /// Reads `q` from the keyboard and calls `quit`; with `go`, Enter presses Go (`GoKey`). Only for an interactive
    /// terminal.
    static func quitOnQ(go: GoMailbox? = nil, _ quit: @escaping @Sendable () -> Void) {
        readKeys({ byte in
            let key = TerminalKey(byte: byte)
            if key == .go { go?.press() }
            return key != .quit
        }, then: quit)
    }

    /// Hands each key to `onKey` until it returns false (or input ends), then calls `then`. Only for an interactive
    /// terminal.
    static func readKeys(_ onKey: @escaping @Sendable (UInt8) -> Bool, then: @escaping @Sendable () -> Void) {
        guard Terminal.isInteractive, isatty(STDIN_FILENO) == 1 else { return }
        Terminal.enableRawInput()
        Thread {
            var byte: UInt8 = 0
            while read(STDIN_FILENO, &byte, 1) == 1, onKey(byte) {}
            then()
        }.start()
    }

    /// IPv4 addresses of this Mac's active network interfaces (not loopback).
    static func localAddresses() -> [String] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }
        var addresses: [String] = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(entry.pointee.ifa_flags)
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                addresses.append(String(cString: host))
            }
        }
        return addresses
    }

    /// `breathtalk token`: mints one token to prove the SDK key works. The token itself is never shown.
    static func checkToken(_ options: inout Options) async throws {
        let (key, file) = sdkKey(&options)
        try options.checkAllUsed()
        guard let key else { throw CLIError("no SDK key: set \(SDKKey.variable) in \(file.path) (or the environment)") }
        let token = try await TokenMinter(sdkKey: key).mint()
        print("SDK key works: organization \(token.organizationId), token valid for \(token.expiresInSeconds.map { "\($0) s" } ?? "a few minutes").")
        print("(The token isn't shown. It was never used and expires on its own.)")
    }
}

/// `breathtalk fake-bridge`: stands in for the iPhone bridge, streaming generated or recorded beats to `breathtalk live`
/// in real time over the same link and client code the phone uses.
enum FakeBridge {
    final class State: @unchecked Sendable {
        private let lock = NSLock()
        private var _connected = false
        private var _buzzes = 0
        private var _refusal: String?
        var connected: Bool {
            get { lock.withLock { _connected } }
            set { lock.withLock { _connected = newValue } }
        }
        var buzzes: Int { lock.withLock { _buzzes } }
        func buzzed() { lock.withLock { _buzzes += 1 } }
        var refusal: String? {
            get { lock.withLock { _refusal } }
            set { lock.withLock { _refusal = newValue } }
        }
        private var _lastScreenLine: String?
        /// A line for a screen update when its phrase or spoken text changed, else nil.
        func screenLine(_ screen: ScreenState) -> String? {
            var parts: [String] = []
            if let phrase = screen.phrase { parts.append("phrase \(phrase) highlighted") }
            if let spoken = screen.spoken { parts.append("spoke \"\(spoken)\"") }
            let line = parts.isEmpty ? "ready" : parts.joined(separator: " · ")
            return lock.withLock {
                guard line != _lastScreenLine else { return nil }
                _lastScreenLine = line
                return line + (screen.speaksIn.map { " · speaks in \($0) s, breathe within \(screen.breatheWithin ?? 0) s" } ?? "")
            }
        }
    }

    static func run(target: BridgeClient.Target, code: String, samples: [SensorSample], label: String) async throws {
        guard let firstTime = samples.first?.time, let lastTime = samples.last?.time else { throw CLIError("nothing to stream") }
        let clock = ContinuousClock()
        let started = clock.now
        let state = State()
        let stamp: @Sendable () -> String = {
            let elapsed = clock.now - started
            return String(format: "[%6.1fs]", Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18)
        }

        let client = BridgeClient(target: target)
        client.start { event in
            switch event {
            case .searching:
                print("\(stamp()) looking for a Mac running breathtalk live (Bonjour \(BridgeServer.serviceType))…")
            case .connected(let endpoint):
                state.connected = true
                print("\(stamp()) connected to \(endpoint)")
            case .disconnected(let reason):
                state.connected = false
                print("\(stamp()) disconnected: \(reason); retrying")
            case .message(.buzz):
                state.buzzed()
                print("\(stamp()) buzz (the Mac confirmed a letter, or a word in the wave game)")
            case .message(.cueStart):
                print("\(stamp()) cue start (the Mac settled: the band lights green and pulses)")
            case .message(.refused(let reason)):
                state.refusal = reason
            case .message(.board(let phrases, _)):
                print("\(stamp()) board: \(phrases.map { "\($0.shortcut) \($0.text)" }.joined(separator: " · "))")
            case .message(.screen(let screen)):
                // The countdown and what was spoken; the per-second ticks in between would flood the log.
                if let line = state.screenLine(screen) { print("\(stamp()) screen: \(line)") }
            case .message(.token), .message(.tokenFailed):
                print("\(stamp()) got a token reply (unexpected; the fake bridge never asks)")
            case .message:
                break
            }
        }
        defer { client.stop() }

        let deadline = clock.now + .seconds(60)
        while !state.connected {
            guard clock.now < deadline else { throw CLIError("no Mac found in 60 s; is breathtalk live running?") }
            try await Task.sleep(for: .milliseconds(100))
        }
        let host = ProcessInfo.processInfo.hostName
        client.send(.hello(device: "fake-bridge on \(host)", sdk: "none", code: code))
        client.send(.status(BandStatus(signedIn: true, band: "simulated", streaming: true)))
        print("\(stamp()) streaming \(label): \(Int(lastTime - firstTime)) s in real time")

        let epochMs = Int64(Date().timeIntervalSince1970 * 1000)
        let streamStart = clock.now
        var beats = 0
        var heartRates = 0
        var nextReport = 10.0
        for sample in samples {
            let offset = sample.time - firstTime
            let due = streamStart + .seconds(offset)
            if due > clock.now { try await Task.sleep(until: due, clock: clock) }
            if let refusal = state.refusal { throw CLIError("the Mac refused the link: \(refusal)") }
            let t = epochMs + Int64((offset * 1000).rounded())
            switch sample {
            case .bbi(_, let ms):
                beats += 1
                client.send(.bbi(t: t, ms: Int(ms.rounded())))
            case .snr(_, let db):
                client.send(.snr(t: t, db: db))
            case .ppg(_, let value):
                client.send(.ppg(t: t, value: value))
            case .hr(_, let bpm):
                heartRates += 1
                client.send(.hr(t: t / 1000, bpm: Int(bpm.rounded())))
            }
            if offset >= nextReport {
                print("\(stamp()) streamed \(Int(offset)) s, \(beats) beats, \(heartRates) heart rates")
                nextReport += 10
            }
        }
        // The Mac speaks the last word after its word gap; stay connected long enough to see that letter's buzz.
        try await Task.sleep(for: .seconds(3))
        print("\(stamp()) done: sent \(beats) beats and \(heartRates) heart rates; the Mac buzzed \(state.buzzes) time\(state.buzzes == 1 ? "" : "s")")
    }
}
