import Foundation

/// Cleans the band's once-a-second heart rate before it becomes the detector's signal, the way `BBICleaner` cleans
/// beats: drops implausible readings and rejects outliers against the recent median. There's no missed-beat split; a
/// heart-rate reading isn't an interval.
public struct HRCleaner: Sendable {
    public struct Config: Sendable {
        public var minBPM = 30.0
        public var maxBPM = 220.0
        /// Largest accepted change from the recent median. A deliberate inhale moves heart rate about 25%.
        public var tolerance = 0.35
        public var window = 5
        /// After this many rejections in a row the level has really changed, so the reference starts over.
        public var maxRejectRun = 4

        public init() {}
    }

    public let config: Config
    public private(set) var acceptedCount = 0
    public private(set) var rejectedCount = 0
    private var recent: [Double] = []
    private var rejectRun = 0

    public init(config: Config = Config()) {
        self.config = config
    }

    /// The reading if it's kept, nil if it's rejected.
    public mutating func clean(bpm: Double) -> Double? {
        guard bpm.isFinite, (config.minBPM...config.maxBPM).contains(bpm) else {
            rejectedCount += 1
            return nil
        }
        if recent.count >= 3, let ref = RobustStats.median(recent), abs(bpm - ref) / ref > config.tolerance {
            rejectedCount += 1
            rejectRun += 1
            if rejectRun >= config.maxRejectRun {
                recent.removeAll()
                rejectRun = 0
            }
            return nil
        }
        rejectRun = 0
        recent.append(bpm)
        if recent.count > config.window { recent.removeFirst(recent.count - config.window) }
        acceptedCount += 1
        return bpm
    }
}
