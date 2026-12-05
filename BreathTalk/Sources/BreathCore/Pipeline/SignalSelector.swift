import Foundation

/// Where the detector's heart rate comes from.
public enum HeartSignal: String, Sendable, CaseIterable {
    /// The band's beat-to-beat intervals: the most precise, when they arrive.
    case bbi
    /// The band's once-a-second heart rate: smoother and later, but it may keep coming when beats don't.
    case hr
    /// Beats found on the Mac in the raw PPG waveform: the fallback.
    case ppg
}

public enum SignalMode: Sendable, Equatable {
    /// Beats while they arrive at least `minBeatRate` a second, else heart rate, else PPG beats.
    case auto
    /// Only this source, whatever else arrives.
    case fixed(HeartSignal)
}

/// Picks the detector's source from what's arriving, and changes it only after the new choice has held a while, so a
/// short dropout doesn't flip it back and forth.
public struct SignalSelector: Sendable {
    public struct Config: Sendable {
        /// Beats are used while at least this many a second arrived over `beatWindow`.
        public var minBeatRate = 0.5
        public var beatWindow = 10.0
        /// Heart rate or PPG beats count as arriving if one came this recently.
        public var freshSeconds = 3.0
        /// The first choice is made this long after the first sample, so a stream that starts a moment later still
        /// gets considered.
        public var warmUpSeconds = 3.0
        /// A different choice has to hold this long before the source changes.
        public var holdSeconds = 5.0

        public init() {}
    }

    public let mode: SignalMode
    public let config: Config
    public private(set) var active: HeartSignal?
    private var beatTimes: [Double] = []
    private var lastSeen: [HeartSignal: Double] = [:]
    private var firstTime: Double?
    private var candidate: (signal: HeartSignal, since: Double)?

    public init(mode: SignalMode = .auto, config: Config = Config()) {
        self.mode = mode
        self.config = config
        if case .fixed(let signal) = mode { active = signal }
    }

    /// Notes that `signal` produced a sample at `time` and returns the source to use now.
    @discardableResult
    public mutating func observe(_ signal: HeartSignal, at time: Double) -> HeartSignal? {
        guard mode == .auto else { return active }
        if firstTime == nil { firstTime = time }
        lastSeen[signal] = max(lastSeen[signal] ?? time, time)
        if signal == .bbi {
            beatTimes.append(time)
            if let drop = beatTimes.firstIndex(where: { $0 > time - config.beatWindow }), drop > 0 { beatTimes.removeFirst(drop) }
        }
        guard let first = firstTime, time - first >= config.warmUpSeconds else { return active }
        guard let preferred = preferred(at: time), preferred != active else {
            candidate = nil
            return active
        }
        if active == nil {
            active = preferred
        } else if let candidate, candidate.signal == preferred {
            if time - candidate.since >= config.holdSeconds {
                active = preferred
                self.candidate = nil
            }
        } else {
            candidate = (preferred, time)
        }
        return active
    }

    /// The best source arriving at `time`, or nil if nothing is.
    public func preferred(at time: Double) -> HeartSignal? {
        let window = min(config.beatWindow, time - (firstTime ?? time))
        let recentBeats = beatTimes.filter { $0 > time - config.beatWindow }.count
        if window > 0, recentBeats >= 2, Double(recentBeats) / window >= config.minBeatRate { return .bbi }
        for signal in [HeartSignal.hr, .ppg] {
            if let seen = lastSeen[signal], time - seen <= config.freshSeconds { return signal }
        }
        return nil
    }
}
