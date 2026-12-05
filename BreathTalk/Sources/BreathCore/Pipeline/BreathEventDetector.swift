import Foundation

/// Finds deliberate breaths in the heart-rate signal.
///
/// A deliberate deep inhale raises heart rate 15–25 bpm against 3–6 bpm for a normal breath (the clinical deep-breathing
/// test). Pipeline, all causal, on a 10 Hz grid: subtract a 30 s running median, low-pass at 0.35 Hz, then a hysteresis
/// threshold scaled by the resting noise level that a quiet start measures (no calibration screen).
public struct BreathEventDetector: Sendable {
    public struct Config: Sendable {
        public var sampleRate = 10.0
        public var baselineSeconds = 30.0
        public var lowPassHz = 0.35
        /// Breathe normally this long at the start; the last part sets the noise level σ, which then stays frozen.
        public var settleSeconds = 30.0
        /// The first part of the settle window is skipped while the baseline fills.
        public var settleSkipSeconds = 10.0
        public var thresholdSigmas = 2.5
        /// Floor on the high threshold, so a very calm start can't make normal breaths count.
        public var minThresholdBpm = 4.0
        /// The low threshold is this fraction of the high one.
        public var lowRatio = 0.5
        /// Two peaks inside one event are split at a dip lower than this fraction of the smaller peak.
        public var splitDipRatio = 0.6
        /// No breath lasts this long. A candidate that does is heart rate settling at a new level: the baseline learns
        /// it, and no breath is reported.
        public var maxEventSeconds = 25.0
        /// Floor on σ, so a perfectly steady settle window (or quantized data) can't make the noise level zero.
        public var minSigma = 0.25
        /// Skips settling when the noise level is already known (bpm).
        public var fixedSigma: Double?
        public var traceSeconds = 40.0

        public init() {}
    }

    public struct TracePoint: Sendable, Equatable {
        public var time: Double
        /// Detrended, filtered heart rate in bpm above baseline.
        public var value: Double
    }

    public let config: Config
    public private(set) var sigma: Double?
    public private(set) var trace: [TracePoint] = []
    private var baseline: RunningQuantile
    private var lowPass: Biquad
    private var primed = false
    private var firstTime: Double?
    private var lastTime: Double?
    private var settleValues: [Double] = []
    private var candidate: [TracePoint] = []
    /// Raw heart rate behind `candidate`, held back from the baseline unless the candidate turns out not to be a breath.
    private var candidateBPM: [Double] = []
    private var crossedHigh = false

    public init(config: Config = Config()) {
        self.config = config
        baseline = RunningQuantile(capacity: max(1, Int(config.baselineSeconds * config.sampleRate)))
        lowPass = .lowPass(cutoff: config.lowPassHz, sampleRate: config.sampleRate)
        sigma = config.fixedSigma.map { max($0, config.minSigma) }
    }

    /// High threshold in bpm, once the noise level is known.
    public var thresholdHigh: Double? {
        sigma.map { max(config.thresholdSigmas * $0, config.minThresholdBpm) }
    }

    public var thresholdLow: Double? { thresholdHigh.map { $0 * config.lowRatio } }

    /// True while the signal sits above the low threshold: a breath may be forming, so gap timers should wait.
    public var isPending: Bool { !candidate.isEmpty }

    /// When the breath that may be forming crossed the low threshold, while one is.
    public var pendingSince: Double? { candidate.first?.time }

    /// 0…1 through the quiet start; 1 once the noise level is set.
    public var settleProgress: Double {
        if sigma != nil { return 1 }
        guard let first = firstTime, let last = lastTime else { return 0 }
        return min(1, (last - first) / config.settleSeconds)
    }

    /// Feeds one grid sample of heart rate (bpm). Returns breaths that just finished.
    public mutating func push(time: Double, bpm: Double) -> [BreathEvent] {
        if firstTime == nil { firstTime = time }
        lastTime = time
        // The baseline learns only between breaths. Back-to-back deliberate breaths keep heart rate up for more than
        // half the window, which would otherwise drag the median up and shrink the later breaths of a letter.
        if candidate.isEmpty { baseline.push(bpm) }
        let detrended = bpm - (baseline.value ?? bpm)
        if !primed {
            lowPass.prime(detrended)
            primed = true
        }
        let value = lowPass.process(detrended)
        let point = TracePoint(time: time, value: value)
        trace.append(point)
        let keepAfter = time - config.traceSeconds
        if let drop = trace.firstIndex(where: { $0.time >= keepAfter }), drop > 0 { trace.removeFirst(drop) }

        guard let high = thresholdHigh else {
            settle(point)
            return []
        }
        let low = high * config.lowRatio

        if candidate.isEmpty {
            if value >= low {
                candidate = [point]
                candidateBPM = [bpm]
                crossedHigh = value >= high
            }
            return []
        }
        candidate.append(point)
        candidateBPM.append(bpm)
        if value >= high { crossedHigh = true }
        let tooLong = time - candidate[0].time > config.maxEventSeconds
        guard value < low || tooLong else { return [] }
        let finished = candidate
        let real = crossedHigh && !tooLong
        if tooLong {
            // Learn the new level, and restart the filter there so its memory of the old level can't fake a breath.
            candidateBPM.forEach { baseline.push($0) }
            if let base = baseline.value { lowPass.prime(bpm - base) }
        }
        candidate = []
        candidateBPM = []
        crossedHigh = false
        return real ? measure(finished, high: high) : []
    }

    private mutating func settle(_ point: TracePoint) {
        guard let first = firstTime else { return }
        if point.time - first >= config.settleSkipSeconds { settleValues.append(point.value) }
        if point.time - first >= config.settleSeconds, settleValues.count >= 20 {
            sigma = RobustStats.robustSigma(settleValues).map { max($0, config.minSigma) }
            settleValues = []
        }
    }

    private func measure(_ samples: [TracePoint], high: Double) -> [BreathEvent] {
        guard let sigma else { return [] }
        return split(samples, high: high).compactMap { seg -> BreathEvent? in
            guard let peakIndex = seg.indices.max(by: { seg[$0].value < seg[$1].value }),
                  seg[peakIndex].value >= high else { return nil }
            let peak = seg[peakIndex].value
            let half = peak / 2
            var l = peakIndex
            while l > 0, seg[l - 1].value >= half { l -= 1 }
            let leftTime = l > 0 ? Self.crossing(seg[l - 1], seg[l], level: half) : seg[0].time
            var r = peakIndex
            while r < seg.count - 1, seg[r + 1].value >= half { r += 1 }
            let rightTime = r < seg.count - 1 ? Self.crossing(seg[r], seg[r + 1], level: half) : seg[seg.count - 1].time
            let peakTime = seg[peakIndex].time
            return BreathEvent(
                start: seg[0].time,
                end: seg[seg.count - 1].time,
                width: rightTime - leftTime,
                rise: peakTime - leftTime,
                climb: peakTime - onset(beforePeakAt: peakTime, peak: peak),
                peak: peak / sigma,
                origin: .detected
            )
        }
    }

    /// Where the final rise to a peak began: the last crossing of 20% of the peak before it, or an earlier trough,
    /// whichever comes first walking back. A normal breath just before a deliberate one makes a small bump of its own;
    /// stopping at the trough between them keeps that bump out of the measurement.
    private func onset(beforePeakAt peakTime: Double, peak: Double) -> Double {
        guard var i = trace.lastIndex(where: { $0.time <= peakTime }) else { return peakTime }
        let floor = 0.2 * peak
        while i > 0 {
            let prev = trace[i - 1]
            if prev.value < floor { return Self.crossing(prev, trace[i], level: floor) }
            let isTrough = i >= 2 && prev.value <= trace[i].value && prev.value <= trace[i - 2].value
            if isTrough, prev.value < 0.6 * peak { return prev.time }
            i -= 1
        }
        return trace[0].time
    }

    /// Splits merged breaths at the deepest dip whose two sides both reach the high threshold.
    private func split(_ seg: [TracePoint], high: Double) -> [[TracePoint]] {
        let n = seg.count
        guard n >= 5 else { return [seg] }
        var prefixMax = [Double](repeating: 0, count: n)
        var suffixMax = [Double](repeating: 0, count: n)
        prefixMax[0] = seg[0].value
        for i in 1..<n { prefixMax[i] = max(prefixMax[i - 1], seg[i].value) }
        suffixMax[n - 1] = seg[n - 1].value
        for i in stride(from: n - 2, through: 0, by: -1) { suffixMax[i] = max(suffixMax[i + 1], seg[i].value) }

        var best: (index: Int, ratio: Double)?
        for m in 1..<(n - 1) where seg[m].value <= seg[m - 1].value && seg[m].value <= seg[m + 1].value {
            let left = prefixMax[m - 1], right = suffixMax[m + 1]
            guard left >= high, right >= high else { continue }
            let ratio = seg[m].value / min(left, right)
            if ratio < (best?.ratio ?? .infinity) { best = (m, ratio) }
        }
        guard let best, best.ratio < config.splitDipRatio else { return [seg] }
        return split(Array(seg[...best.index]), high: high) + split(Array(seg[best.index...]), high: high)
    }

    private static func crossing(_ a: TracePoint, _ b: TracePoint, level: Double) -> Double {
        guard b.value != a.value else { return b.time }
        return a.time + (level - a.value) / (b.value - a.value) * (b.time - a.time)
    }
}
