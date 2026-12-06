import Foundation
import BreathCore

extension SessionLog {
    /// What the bridge would send for a simulated user breathing `script`, for a demo with no recording at all: the
    /// phone links as `device` and reports a charged, streaming band, then the band delivers a packet every `packet`
    /// seconds, each arriving 50–300 ms later (in order, as over one TCP stream) on a Mac clock that started
    /// `macHeadStart` s earlier.
    public static func synthetic(_ script: String, physiology: SyntheticPhysiology.Config = .init(), seed: UInt64 = 1,
                                 engine: BreathTalkEngine.Config = .init(), packet: Double = 1, sharedStamps: Bool = false,
                                 device: String = "simulated band", macHeadStart: Double = 42) throws -> [Record] {
        let simulation = try BreathSimulation.run(script: script, physiology: physiology, seed: seed, engine: engine)
        let epoch: Int64 = 1_764_900_000_000
        var rng = SeededRandom(seed: 11)
        var latency: [Double: Double] = [:]
        var records = [
            Record(at: macHeadStart - 0.5, message: .hello(device: device, sdk: "7.0.0", code: nil)),
            Record(at: macHeadStart - 0.4, message: .status(BandStatus(signedIn: true, band: "connected", streaming: true,
                                                                      battery: 80, worn: true))),
        ]
        for case .sample(let sample) in simulation.events {
            let sent = (sample.time / packet).rounded(.up) * packet
            if latency[sent] == nil { latency[sent] = Double.random(in: 0.05...0.3, using: &rng) }
            let arrival = macHeadStart + sent + latency[sent]! + Double(records.count) * 1e-6
            let stamp = epoch + Int64(((sharedStamps ? sent : sample.time) * 1000).rounded())
            let message: BridgeMessage = switch sample {
            case .bbi(_, let ms): .bbi(t: stamp, ms: Int(ms.rounded()))
            case .snr(_, let db): .snr(t: stamp / 1000, db: db)
            case .ppg(_, let value): .ppg(t: stamp, value: value)
            case .hr(_, let bpm): .hr(t: stamp / 1000, bpm: Int(bpm.rounded()))
            }
            records.append(Record(at: arrival, message: message))
        }
        return records
    }

    /// The same records `offset` seconds later.
    public static func shifted(_ records: [Record], by offset: Double) -> [Record] {
        records.map { Record(at: $0.at + offset, message: $0.message) }
    }
}

/// A muted dry run of a demo session at full speed: what it will say and when, so a bad take is caught before the
/// room sees it. Times are seconds from the session's first message.
public enum DemoCheck {
    public struct Report: Sendable, Equatable {
        public var duration: Double
        /// When the detector finished settling (noise level set).
        public var settledAt: Double?
        public var firstSymbolAt: Double?
        public var spoken: [Spoken]
        /// Where `demo --from` can start: a little before the first breath. Skipped time still runs (silently), so
        /// the detector has settled either way.
        public var suggestedFrom: Double?
    }

    public struct Spoken: Sendable, Equatable {
        public var at: Double
        public var text: String
    }

    /// Seconds of lead-in `suggestedFrom` leaves before the first breath is classified: a slow 6 s inhale, its
    /// exhale, and a moment of the settled panel.
    public static let leadIn = 15.0

    public static func run(_ records: [SessionLog.Record], config: BreathTalkEngine.Config = .init(),
                           store: VocabularyStore = InMemoryVocabularyStore()) -> Report {
        let start = records.first?.at ?? 0
        let engine = BreathTalkEngine(config: config, composer: Composer(store: store))
        var settledAt: Double?
        var firstSymbolAt: Double?
        var spoken: [Spoken] = []
        for event in SessionLog.events(records) {
            for output in engine.handle(event) {
                switch output {
                case .symbol:
                    if firstSymbolAt == nil { firstSymbolAt = engine.now - start }
                case .effect(.speak(let text)):
                    spoken.append(Spoken(at: engine.now - start, text: text))
                default:
                    break
                }
            }
            if settledAt == nil, engine.pipeline.detector.sigma != nil { settledAt = engine.now - start }
        }
        let duration = (records.last?.at ?? start) - start
        let suggested = firstSymbolAt.map { max(0, ($0 - leadIn).rounded(.down)) }
        return Report(duration: duration, settledAt: settledAt, firstSymbolAt: firstSymbolAt, spoken: spoken,
                      suggestedFrom: suggested.flatMap { $0 > 0 ? $0 : nil })
    }
}

extension DemoCheck.Report {
    /// One line: "42 s settle · speaks "I need water" at 1:58 · first breath at 1:20 · try --from 65".
    public var summary: String {
        func clock(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
        var parts = ["\(clock(duration)) long"]
        parts.append(settledAt.map { "settled at \(clock($0))" } ?? "NEVER SETTLED (no usable heartbeat data)")
        if let firstSymbolAt { parts.append("first breath at \(clock(firstSymbolAt))") } else { parts.append("NO BREATHS found") }
        parts += spoken.map { "speaks \"\($0.text)\" at \(clock($0.at))" }
        if spoken.isEmpty { parts.append("SAYS NOTHING") }
        if let suggestedFrom { parts.append("try --from \(Int(suggestedFrom))") }
        return parts.joined(separator: " · ")
    }

    /// The take is usable: it settles, and says something.
    public var passes: Bool { settledAt != nil && !spoken.isEmpty }
}

/// A recorded session played as if the band were live: the same label, phone line and log notices as `breathtalk live`,
/// in real time, through the same session mapping.
///
/// - With `waitForStart`, it first shows live's "waiting for the iPhone bridge" line, ticking on the wall clock, until
///   `begin()` (the presenter's key); the recording then starts half a second later, so it looks like the phone linking.
/// - Everything before `from` seconds into the recording runs at once and quietly (`quietUntil`), so the detector is
///   settled and the dead air is skipped.
/// - With `holdAtEnd`, it keeps ticking on the last screen after the recording ends, until `stop()`.
public final class DemoSource: SignalSource, @unchecked Sendable {
    public struct Config: Sendable {
        /// Playback speed; nil plays as fast as possible.
        public var speed: Double? = 1
        /// Seconds into the recording that play in real time; what comes before runs at once.
        public var from = 0.0
        public var waitForStart = false
        public var holdAtEnd = false
        /// Shown while waiting, as `live` does.
        public var linkCode: String?
        public var addressHint: String?
        public var tickInterval = 0.05
        /// From `begin()` to the recording's first message.
        public var startDelay = 0.5

        public init() {}
    }

    public let name: String
    public let records: [SessionLog.Record]
    public let config: Config
    private let lock = NSLock()
    private var begun = false
    private var status: String?
    private var link: LinkStatus?
    private var notices: [String] = []
    private var quiet: Double?
    private var continuation: AsyncStream<SourceEvent>.Continuation?

    public init(name: String, records: [SessionLog.Record], config: Config = Config()) {
        self.name = name
        self.records = records
        self.config = config
    }

    /// The same as `LiveSource`'s, so the panel's title and hints match live.
    public var label: String { "live band (iPhone bridge)" }

    public var statusLine: String {
        lock.withLock { status ?? LiveSession.waitingLine(linkCode: config.linkCode, addressHint: config.addressHint) }
    }

    /// The phone and the band as fields, as `LiveSource.linkStatus` gives them (the `--web` page).
    public var linkStatus: LinkStatus {
        lock.withLock {
            var current = link ?? LinkStatus(phoneConnected: false)
            current.linkCode = config.linkCode
            current.addressHint = config.addressHint
            return current
        }
    }

    public func takeNotices() -> [String] {
        lock.withLock {
            defer { notices.removeAll() }
            return notices
        }
    }

    /// Adds a line to the notices, as `LiveSource.announce` does.
    public func announce(_ text: String) {
        lock.withLock { notices.append(text) }
    }

    /// Engine time before which playback is catching up: nothing then should be spoken or drawn.
    public var quietUntil: Double? { lock.withLock { quiet } }

    /// Starts the recording (the presenter's key), when waiting for it.
    public func begin() {
        lock.withLock { begun = true }
    }

    /// Whether `begin()` was called.
    public var hasBegun: Bool { lock.withLock { begun } }

    /// Ends the stream (the `q` key).
    public func stop() {
        lock.withLock { continuation }?.finish()
    }

    public func events() -> AsyncStream<SourceEvent> {
        AsyncStream { continuation in
            lock.withLock { self.continuation = continuation }
            let task = Task {
                await self.play(continuation)
                continuation.finish()
            }
            continuation.onTermination = { [weak self] _ in
                task.cancel()
                self?.lock.withLock { self?.continuation = nil }
            }
        }
    }

    private func play(_ out: AsyncStream<SourceEvent>.Continuation) async {
        let clock = ContinuousClock()
        let started = clock.now
        func wall() -> Double {
            let elapsed = clock.now - started
            return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18
        }
        let interval = config.tickInterval
        var now = 0.0

        if config.waitForStart {
            while !Task.isCancelled, !lock.withLock({ begun }) {
                try? await Task.sleep(for: .seconds(interval))
                now = wall()
                out.yield(.tick(now))
            }
        }
        guard !Task.isCancelled, let first = records.first?.at else { return }

        // Engine time only moves forward: after waiting, the recording lands just after the last tick.
        let offset = config.waitForStart ? now + config.startDelay - first : 0
        let frames = SessionLog.frames(SessionLog.shifted(records, by: offset), tickInterval: interval)
        let start = first + offset
        let quietUntil = config.from > 0 ? start + config.from : nil
        lock.withLock { quiet = quietUntil }

        // Engine time `anchor` plays at wall time `anchorWall`; anything earlier (the catch-up) goes at once.
        let anchor = quietUntil ?? (config.waitForStart ? now : start)
        let anchorWall = clock.now
        func pace(_ t: Double) async {
            guard let speed = config.speed, speed > 0, t > anchor else { return }
            let due = anchorWall + .seconds((t - anchor) / speed)
            if due > clock.now { try? await Task.sleep(until: due, clock: clock) }
        }

        for frame in frames {
            for tick in frame.ticks {
                guard case .tick(let t) = tick else { continue }
                await pace(t)
                if Task.isCancelled { return }
                out.yield(tick)
                now = t
            }
            // Samples go when their message arrived: a beat's own time can be earlier (or slightly later) than that.
            await pace(frame.at)
            if Task.isCancelled { return }
            lock.withLock {
                status = frame.status
                link = frame.link
                notices += frame.notices
            }
            for event in frame.events { out.yield(event) }
        }

        guard config.holdAtEnd else { return }
        let holdWall = clock.now
        let holdBase = now
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(interval))
            let elapsed = clock.now - holdWall
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18
            out.yield(.tick(holdBase + seconds * (config.speed ?? 1)))
        }
    }
}
