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

    public init(detector: BreathEventDetector.Config = .init(), cleaner: BBICleaner.Config = .init(), signal: SignalMode = .auto,
                watch: SignalWatch.Config = .init()) {
        self.watch = SignalWatch(config: watch)
        cleanerConfig = cleaner
        self.cleaner = BBICleaner(config: cleaner)
        hrCleaner = HRCleaner()
        self.resampler = BeatResampler(rate: detector.sampleRate)
        self.detector = BreathEventDetector(config: detector)
        selector = SignalSelector(mode: signal)
    }

    public var isPending: Bool { detector.isPending }

    /// Switches the detector's early peak confirmation (`BreathEventDetector.earlyConfirm`).
    public mutating func setEarlyConfirm(_ on: Bool) { detector.earlyConfirm = on }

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
            for found in ppgBeats.push(time: time, value: value) where use(.ppg, at: found.time) {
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
        var events: [BreathEvent] = []
        if let newest = coverage.lastTime { observe(now: newest) }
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
}
