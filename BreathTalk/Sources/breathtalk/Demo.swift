import Darwin
import Foundation
import BreathCore
import BreathLink

extension DemoSource: StatusReporting {}
extension DemoSource: CatchingUp {}
extension DemoSource: LinkStatusReporting {}

/// `breathtalk demo`: a recorded live session through the live panel, in real time with speech, so the demo looks the
/// same when the band won't cooperate. See docs/project/demo-runbook.md.
enum DemoCommands {
    static let defaultSession = "sessions/demo.ndjson"

    @MainActor
    static func run(_ options: inout Options) async throws {
        let engine = try BreathTalkCLI.engineConfig(&options)
        let (name, records) = try session(&options, engine: engine)
        let from = try options.double("from") ?? 0
        guard from.isFinite, from >= 0 else { throw CLIError("--from is seconds into the session, 0 or more") }
        let duration = (records.last?.at ?? 0) - (records.first?.at ?? 0)
        guard from < duration else { throw CLIError("--from \(Int(from)) is past the end; \(name) is \(Int(duration)) s long") }

        if options.flag("check") {
            let vocabURL = options.string("vocab").map { URL(fileURLWithPath: $0) } ?? JSONVocabularyStore.defaultURL()
            try options.checkAllUsed()
            let report = DemoCheck.run(records, config: engine, store: InMemoryVocabularyStore(JSONVocabularyStore(url: vocabURL).load()))
            print("\(name): \(report.summary)")
            if from > 0, let first = report.firstSymbolAt, from > first {
                print("warning: --from \(Int(from)) skips the first breath (at \(Int(first)) s); what it starts says isn't heard")
            }
            guard report.passes else { throw CLIError("this take won't demo well; record another (docs/project/demo-runbook.md)") }
            return
        }

        // On a terminal it opens on live's waiting screen and holds the last one; piped (--plain), it just plays.
        let interactive = Terminal.isInteractive && isatty(STDIN_FILENO) == 1 && !options.flag("plain")
        var config = DemoSource.Config()
        config.speed = try BreathTalkCLI.speed(&options)
        config.from = from
        config.waitForStart = interactive
        config.holdAtEnd = interactive
        config.linkCode = try LiveCommands.linkCode(&options)
        let port = try LiveCommands.port(&options)
        let local = options.flag("local")
        if !local, let address = LiveCommands.localAddresses().first {
            config.addressHint = port == BridgeServer.defaultPort ? address : "\(address):\(port)"
        }
        let source = DemoSource(name: name, records: records, config: config)
        // The notices live opens with. Local reads only: the key file is checked, never used.
        let (key, file) = LiveCommands.sdkKey(&options)
        for line in LiveCommands.keyIntro(key, file: file) { source.announce(line) }
        source.announce(local ? "listening on 127.0.0.1:\(port) (this Mac only)"
                              : "listening on port \(port), advertised over Bonjour as \(BridgeServer.serviceType)")
        let tag = options.flag("no-tag") ? nil : "demo · space starts"

        // Space or Enter begins a waiting demo; after that, Enter is Go (`GoKey`), as in live.
        let go = GoMailbox()
        let waits = config.waitForStart
        LiveCommands.readKeys({ byte in
            let key = TerminalKey(byte: byte)
            if key == .go, !waits || source.hasBegun { go.press() } else if key == .space || key == .go { source.begin() }
            return key != .quit
        }, then: { source.stop() })
        try await BreathTalkCLI.play(source, config: engine, options: &options, saveByDefault: false, tag: tag,
                                     speakByDefault: true, go: go)
        Terminal.restore()
    }

    /// The session to play: the file given, else `--script`, else sessions/demo.ndjson.
    static func session(_ options: inout Options, engine: BreathTalkEngine.Config) throws -> (String, [SessionLog.Record]) {
        let script = options.string("script")
        if let path = options.positional.first {
            guard script == nil else { throw CLIError("give a recorded session or --script, not both") }
            return try read(path)
        }
        if let script {
            var physiology = SyntheticPhysiology.Config()
            physiology.noise = try options.double("noise") ?? 1
            physiology.missedBeatRate = try options.double("missed") ?? 0
            physiology.streams = try BreathTalkCLI.simulatedStreams(&options, signal: engine.signal)
            BreathTalkCLI.fusionSim(&physiology, config: engine, options: &options)
            physiology.hrSmoothingSeconds = try BreathTalkCLI.hrSmoothing(&options)
            let seed = try options.int("seed") ?? 1
            guard seed >= 0 else { throw CLIError("--seed must be 0 or more") }
            return ("\"\(script)\" (simulated)",
                    try SessionLog.synthetic(script, physiology: physiology, seed: UInt64(seed), engine: engine))
        }
        if FileManager.default.fileExists(atPath: defaultSession) { return try read(defaultSession) }
        let recorded = (try? FileManager.default.contentsOfDirectory(atPath: "sessions"))?
            .filter { $0.hasPrefix("live-") && $0.hasSuffix(".ndjson") }.sorted() ?? []
        var message = "no \(defaultSession). Copy a good take there, give a file, or use --script \"W\""
        if !recorded.isEmpty { message += "\nrecorded sessions here: " + recorded.suffix(5).map { "sessions/\($0)" }.joined(separator: " ") }
        throw CLIError(message)
    }

    private static func read(_ path: String) throws -> (String, [SessionLog.Record]) {
        let url = URL(fileURLWithPath: path)
        guard url.pathExtension == "ndjson" else {
            throw CLIError("demo plays a recorded live session (.ndjson); for a sensor CSV, use breathtalk replay")
        }
        let records = try SessionLog.read(try String(contentsOf: url, encoding: .utf8))
        guard !records.isEmpty else { throw CLIError("\(url.lastPathComponent) is empty") }
        return (url.lastPathComponent, records)
    }
}
