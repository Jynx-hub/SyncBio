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
    /// How much of recent time the active source's samples cover (`BeatCoverage`).
    public private(set) var coverage = BeatCoverage()
    /// Gates the settle on steady beats and holds reads on a weak signal (`SignalWatch`).
    public private(set) var watch: SignalWatch
    /// Breaths dropped because the signal was weak.
    public private(set) var heldBreaths = 0
    private var notices: [SignalNotice] = []
    /// Whether any sample has arrived, so the detector is settling or settled rather than waiting for the band.
    public private(set) var sawSamples = false
    private let cleanerConfig: BBICleaner.Config
    /// The fused breath signal (`--signal fused`): nil runs heart rate alone, as always.
    public private(set) var fusion: RespiratoryFusion?
    private var fusionPPG = FusionPPG()

    public init(detector: BreathEventDetector.Config = .init(), cleaner: BBICleaner.Config = .init(), signal: SignalMode = .auto,
                watch: SignalWatch.Config = .init(), fusion: RespiratoryFusion.Config? = nil) {
        self.watch = SignalWatch(config: watch)
        cleanerConfig = cleaner
        self.fusion = fusion.map { RespiratoryFusion(config: $0) }
        self.cleaner = BBICleaner(config: cleaner)
        hrCleaner = HRCleaner()
        self.resampler = BeatResampler(rate: detector.sampleRate)
        self.detector = BreathEventDetector(config: detector)
        selector = SignalSelector(mode: signal)
    }

    public var isPending: Bool { detector.isPending }

    /// Calibration: don't wait on the start gate, and finish the quiet start in `seconds` (typically 20). Does nothing
    /// once σ is already known, so a warm band is left as it is.
    public mutating func prepareShortCalibrationSettle(seconds: Double = 20) {
        guard detector.sigma == nil else { return }
        detector.config.settleSeconds = seconds
        watch.config.startGate = false
    }

    /// Adopts the best σ already in hand (`BreathEventDetector.acceptBestSigma`).
    public mutating func acceptBestSigma() -> Bool { detector.acceptBestSigma() }

    /// Switches the detector's early peak confirmation (`BreathEventDetector.earlyConfirm`).
    public mutating func setEarlyConfirm(_ on: Bool) { detector.earlyConfirm = on }

    /// Sets the peak (bpm) the detector confirms when overdue instead of letting it go late (`confirmLateAbove`).
    public mutating func setLateConfirm(_ bpm: Double?) { detector.confirmLateAbove = bpm }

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
            coverage.record(time: time, covering: 1)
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
        coverage.record(time: time, covering: ms / 1000)
        var events: [BreathEvent] = []
        for beat in cleaner.clean(time: time, ms: ms) {
            events += detect(resampler.push(time: beat.time, ms: beat.ms), bpm: 60_000 / beat.ms)
        }
        return level == .bad ? [] : events
    }

    private mutating func detect(_ points: [(time: Double, bpm: Double)], bpm: Double) -> [BreathEvent] {
        heartRate = heartRate.map { $0 + 0.2 * (bpm - $0) } ?? bpm
        if let newest = coverage.lastTime { observe(now: newest) }
        if fusion != nil {
            for point in points { fusion?.push(.hr, time: point.time, value: point.bpm) }
            return fused()
        }
        return pushDetector(points)
    }

    /// Runs points through the detector, then the signal checks: settle notices, confidence, and the weak-signal hold.
    private mutating func pushDetector(_ points: [(time: Double, bpm: Double)]) -> [BreathEvent] {
        var events: [BreathEvent] = []
        let before = (restarts: detector.settleRestarts, settled: detector.sigma != nil)
        for point in points {
            let gaps = detector.settleGapPauses, previous = detector.trace.last?.time
            events += detector.push(time: point.time, bpm: point.bpm)
            if detector.settleGapPauses > gaps, let previous { notices.append(.settleGap(seconds: point.time - previous)) }
        }
        noteSettle(before)
        for i in events.indices {
            events[i].confidence = BreathConfidence.score(events[i], coverage: coverage, sigma: detector.sigma,
                                                          threshold: detector.thresholdHigh)
        }
        let kept = events.filter { !watch.holds($0) }
        if kept.count < events.count {
            heldBreaths += events.count - kept.count
            notices += Array(repeating: .heldBreath, count: events.count - kept.count)
        }
        return kept
    }

    /// Re-judges the signal at `now` (the engine calls this on every tick, so a band that stops shows up even with no
    /// samples coming).
    public mutating func observe(now: Double) {
        let (action, said) = watch.observe(now: now, coverage: coverage, settled: detector.sigma != nil)
        notices += said
        if case .restartSettle(let time) = action { detector.restartSettle(at: time) }
    }

    /// What the signal checks said since the last call.
    public mutating func takeNotices() -> [SignalNotice] {
        defer { notices = [] }
        return notices
    }

    /// Notices for a settle that just restarted on a noisy σ, or just kept one.
    private mutating func noteSettle(_ before: (restarts: Int, settled: Bool)) {
        let config = detector.config
        if detector.settleRestarts > before.restarts, let sigma = detector.lastRejectedSigma, let limit = config.maxSettleSigma {
            notices.append(.noisyRestart(sigma: sigma, limit: limit, attempt: detector.settleRestarts, of: config.maxSettleRestarts))
        }
        if !before.settled, let sigma = detector.sigma, let threshold = detector.thresholdHigh,
           let limit = config.maxSettleSigma, sigma > limit {
            notices.append(.noisyAccepted(sigma: sigma, threshold: threshold))
        }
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
        return pushDetector(points.map { (time: $0.time, bpm: $0.bpm) })
    }
}

/// The PPG-derived inputs of `RespiratoryFusion` that `BreathPipeline` keeps besides its own source.
struct FusionPPG: Sendable {
    var baseline = PPGBaselineTracker()
    var cleaner = BBICleaner()
    var resampler = BeatResampler(rate: 10)
}
