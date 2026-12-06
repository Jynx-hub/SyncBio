import Foundation

/// Cleans a beat-to-beat interval stream before it becomes heart rate.
/// Drops implausible intervals, rejects outliers against the recent median, and splits an interval that spans a missed beat.
public struct BBICleaner: Sendable {
    public struct Config: Sendable {
        public var minMs = 300.0
        public var maxMs = 2000.0
        /// Largest accepted change from the recent median. A deliberate inhale moves heart rate about 25% over several
        /// beats, so this stays above that.
        public var tolerance = 0.35
        public var window = 5
        public var missedBeatRatio = 1.7...2.3
        /// After this many rejections in a row the rhythm has really changed, so the reference starts over.
        public var maxRejectRun = 4

        public init() {}
    }

    public struct Beat: Sendable, Equatable {
        public var time: Double
        public var ms: Double
    }

    public let config: Config
    public private(set) var acceptedCount = 0
    public private(set) var rejectedCount = 0
    public private(set) var splitCount = 0
    private var recent: [Double] = []
    private var rejectRun = 0

    public init(config: Config = Config()) {
        self.config = config
    }

    /// Cleans one interval that ended at `time` (seconds). A split missed beat returns two beats; a rejected one returns none.
    public mutating func clean(time: Double, ms: Double) -> [Beat] {
        guard ms.isFinite, ms > 0 else {
            rejectedCount += 1
            return []
        }
        if let ref = reference, config.missedBeatRatio.contains(ms / ref), ms / 2 >= config.minMs {
            let half = ms / 2
            remember(half)
            remember(half)
            acceptedCount += 2
            splitCount += 1
            return [Beat(time: time - half / 1000, ms: half), Beat(time: time, ms: half)]
        }
        guard (config.minMs...config.maxMs).contains(ms) else {
            rejectedCount += 1
            return []
        }
        if let ref = reference, abs(ms - ref) / ref > config.tolerance {
            rejectedCount += 1
            rejectRun += 1
            if rejectRun >= config.maxRejectRun {
                recent.removeAll()
                rejectRun = 0
            }
            return []
        }
        remember(ms)
        acceptedCount += 1
        return [Beat(time: time, ms: ms)]
    }

    private var reference: Double? {
        recent.count >= 3 ? RobustStats.median(recent) : nil
    }

    private mutating func remember(_ ms: Double) {
        rejectRun = 0
        recent.append(ms)
        if recent.count > config.window { recent.removeFirst(recent.count - config.window) }
    }
}
