import Foundation

/// Band samples in, deliberate breaths out: clean the beats, resample heart rate, detect.
public struct BreathPipeline: Sendable {
    public private(set) var cleaner: BBICleaner
    public private(set) var resampler: BeatResampler
    public private(set) var detector: BreathEventDetector
    public private(set) var quality = QualityGate()
    /// Smoothed heart rate for display.
    public private(set) var heartRate: Double?

    public init(detector: BreathEventDetector.Config = .init(), cleaner: BBICleaner.Config = .init()) {
        self.cleaner = BBICleaner(config: cleaner)
        self.resampler = BeatResampler(rate: detector.sampleRate)
        self.detector = BreathEventDetector(config: detector)
    }

    public var isPending: Bool { detector.isPending }

    public mutating func ingest(_ sample: SensorSample) -> [BreathEvent] {
        switch sample {
        case .bbi(let time, let ms):
            // Judge quality before this beat counts, so the first beats after a dropout can't complete a breath.
            let level = quality.level(at: time)
            quality.recordBeat(time: time)
            var events: [BreathEvent] = []
            for beat in cleaner.clean(time: time, ms: ms) {
                let bpm = 60_000 / beat.ms
                heartRate = heartRate.map { $0 + 0.2 * (bpm - $0) } ?? bpm
                for point in resampler.push(time: beat.time, ms: beat.ms) {
                    events += detector.push(time: point.time, bpm: point.bpm)
                }
            }
            return level == .bad ? [] : events
        case .snr(let time, let db):
            quality.recordSNR(time: time, db: db)
            return []
        case .ppg, .hr:
            return []
        }
    }
}
