import Foundation

/// Band samples in, deliberate breaths out: pick the source, clean it, resample heart rate, detect.
///
/// Only the active source (`SignalSelector`) feeds the detector, so beats and heart rate are never mixed. A change of
/// source starts the cleaning and resampling over but keeps the detector, whose baseline and noise level are in bpm
/// whatever the source.
public struct BreathPipeline: Sendable {
    public private(set) var cleaner: BBICleaner
    public private(set) var hrCleaner: HRCleaner
    public private(set) var resampler: BeatResampler
    public private(set) var detector: BreathEventDetector
    public private(set) var selector: SignalSelector
    /// Beats found in raw PPG. Always running, so it's ready the moment PPG becomes the source.
    public private(set) var ppgBeats = PPGBeatDetector()
    public private(set) var quality = QualityGate()
    /// Smoothed heart rate for display.
    public private(set) var heartRate: Double?
    /// Whether any sample has arrived, so the detector is settling or settled rather than waiting for the band.
    public private(set) var sawSamples = false
    private let cleanerConfig: BBICleaner.Config
    /// The fused breath signal (`--signal fused`): nil runs heart rate alone, as always.
    public private(set) var fusion: RespiratoryFusion?
    private var fusionPPG = FusionPPG()

    public init(detector: BreathEventDetector.Config = .init(), cleaner: BBICleaner.Config = .init(), signal: SignalMode = .auto,
                fusion: RespiratoryFusion.Config? = nil) {
        cleanerConfig = cleaner
        self.fusion = fusion.map { RespiratoryFusion(config: $0) }
        self.cleaner = BBICleaner(config: cleaner)
        hrCleaner = HRCleaner()
        self.resampler = BeatResampler(rate: detector.sampleRate)
        self.detector = BreathEventDetector(config: detector)
        selector = SignalSelector(mode: signal)
    }

    public var isPending: Bool { detector.isPending }

    /// The source feeding the detector, once one has been chosen.
    public var activeSignal: HeartSignal? { selector.active }

    public mutating func ingest(_ sample: SensorSample) -> [BreathEvent] {
        sawSamples = true
        switch sample {
        case .bbi(let time, let ms):
            guard use(.bbi, at: time) else { return [] }
            return beat(time: time, ms: ms)
        case .hr(let time, let bpm):
            guard use(.hr, at: time) else { return [] }
            // Judge quality before this reading counts, so the first readings after a dropout can't complete a breath.
            let level = quality.level(at: time)
            quality.recordBeat(time: time)
            guard let bpm = hrCleaner.clean(bpm: bpm) else { return [] }
            return level == .bad ? [] : detect(resampler.push(time: time, bpm: bpm), bpm: bpm)
        case .snr(let time, let db):
            quality.recordSNR(time: time, db: db)
            return []
        case .ppg(let time, let value):
            var events: [BreathEvent] = []
            let found = ppgBeats.push(time: time, value: value)
            if fusion != nil { events += fusePPG(time: time, value: value, beats: found) }
            for found in found where use(.ppg, at: found.time) {
                events += beat(time: found.time, ms: found.ms)
            }
            return events
        }
    }

    /// Tells the selector `signal` arrived, starts the source's cleaning over if the choice just changed, and says
    /// whether this sample feeds the detector.
    private mutating func use(_ signal: HeartSignal, at time: Double) -> Bool {
        let before = selector.active
        let now = selector.observe(signal, at: time)
        if now != before {
            cleaner = BBICleaner(config: cleanerConfig)
            hrCleaner = HRCleaner()
            resampler = BeatResampler(rate: detector.config.sampleRate, maxGap: resampler.maxGap)
        }
        // Until a source is chosen, any heart sample shows the band is delivering, so the gate can still go stale.
        if now == nil { quality.recordBeat(time: time) }
        return now == signal
    }

    private mutating func beat(time: Double, ms: Double) -> [BreathEvent] {
        // Judge quality before this beat counts, so the first beats after a dropout can't complete a breath.
        let level = quality.level(at: time)
        quality.recordBeat(time: time)
        var events: [BreathEvent] = []
        for beat in cleaner.clean(time: time, ms: ms) {
            events += detect(resampler.push(time: beat.time, ms: beat.ms), bpm: 60_000 / beat.ms)
        }
        return level == .bad ? [] : events
    }

    private mutating func detect(_ points: [(time: Double, bpm: Double)], bpm: Double) -> [BreathEvent] {
        heartRate = heartRate.map { $0 + 0.2 * (bpm - $0) } ?? bpm
        var events: [BreathEvent] = []
        if fusion != nil {
            for point in points { fusion?.push(.hr, time: point.time, value: point.bpm) }
            return fused()
        }
        for point in points { events += detector.push(time: point.time, bpm: point.bpm) }
        return events
    }

    // MARK: Fusion (only with `fusion` set)

    /// The PPG side of the fused signal: pulse sizes, the slow baseline, and PPG beat rate unless PPG beats are the
    /// detector's source already.
    private mutating func fusePPG(time: Double, value: Double, beats: [PPGBeatDetector.Beat]) -> [BreathEvent] {
        // PPG beats show the band is delivering, so a gap in `bbi` alone doesn't silence what the PPG carries.
        let level = quality.level(at: time)
        for point in fusionPPG.baseline.push(time: time, value: value) { fusion?.push(.baseline, time: point.time, value: point.value) }
        for beat in beats {
            quality.recordBeat(time: beat.time)
            fusion?.push(.pulse, time: beat.time, value: beat.amplitude)
            guard selector.active != .ppg else { continue }
            for clean in fusionPPG.cleaner.clean(time: beat.time, ms: beat.ms) {
                for point in fusionPPG.resampler.push(time: clean.time, ms: clean.ms) { fusion?.push(.ppgRate, time: point.time, value: point.bpm) }
            }
        }
        let events = fused()
        return level == .bad ? [] : events
    }

    /// Fused points that are ready, through the detector.
    private mutating func fused() -> [BreathEvent] {
        guard let points = fusion?.drain() else { return [] }
        var events: [BreathEvent] = []
        for point in points { events += detector.push(time: point.time, bpm: point.bpm) }
        return events
    }
}

/// The PPG-derived inputs of `RespiratoryFusion` that `BreathPipeline` keeps besides its own source.
struct FusionPPG: Sendable {
    var baseline = PPGBaselineTracker()
    var cleaner = BBICleaner()
    var resampler = BeatResampler(rate: 10)
}
