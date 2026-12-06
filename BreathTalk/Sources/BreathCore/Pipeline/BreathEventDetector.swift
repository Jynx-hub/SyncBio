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
        /// A noise level saved from an earlier clean warm-up (bpm, a user profile): used once the baseline has filled
        /// (`settleSkipSeconds`), so breaths count from then, until the settle measures this run's own σ, which is then
        /// kept within `priorRange` times the prior.
        public var prior: Double?
        public var priorRange = 0.5...1.5
        public var traceSeconds = 40.0
        /// Report each breath as soon as its peak is confirmed, instead of waiting for heart rate to fall back under the
        /// low threshold (2.5–4.5 s later). Short or long is already decidable at the peak. A peak is confirmed once the
        /// trace falls below `splitDipRatio` of it: from there a new rise splits off as a breath of its own, so a small
        /// bump just before a deep breath can't stand in for it. The engine turns this on in game mode; Morse's letter
        /// gap counts from the breath's end, so an earlier end would shorten it.
        public var reportAtPeak = false
        /// A peak still unconfirmed this long after it looks more like heart rate settling at a new level (an overshoot
        /// that levels off, as on sitting up) than a breath, so it waits for the trace to fall under the low threshold
        /// after all, and a lasting rise drops out as it does without `reportAtPeak`. Synthetic breaths confirm 1.5 s
        /// after their peak (median), 3 s at the 99th percentile.
        public var peakConfirmSeconds = 6.0
        /// Cap on the high threshold (bpm), nil for none, never below `minThresholdBpm`. A user profile replaces it with
        /// a cap from its breath size. A noisy settle (a loose band, a jump) once froze σ at 4–7 bpm,
        /// so the threshold sat at 10–17 bpm while real breaths swing 3–8 bpm and none counted.
        public var maxThresholdBpm: Double? = 6.0
        /// A settle that measures σ above this (bpm) is thrown away and run again (nil: never), up to `maxSettleRestarts`
        /// times; after that its σ stands and `maxThresholdBpm` protects the threshold.
        public var maxSettleSigma: Double? = 4.5
        public var maxSettleRestarts = 2
        /// The heart-rate grid jumping this far (seconds; the resampler bridges gaps up to 5 s, and a change of source
        /// starts it over) pauses the settle for `settleGapPauseSeconds`, so the jump and the filter's swing after it
        /// stay out of the σ window. The settle doesn't run longer for it: on the band of 2026-12-05 beats stopped for
        /// 6–12 s every 20 s or so, and making the time up never let it finish.
        public var settleGapSeconds = 2.0
        public var settleGapPauseSeconds = 5.0
        /// Scan picks only (`earlyConfirm`): a peak is also confirmed once the trace falls below this fraction of it
        /// within `earlyConfirmSeconds` of the peak. A breath falls that fast; an overshoot that levels off doesn't.
        /// Tuned on sim and the band replays of 2026-12-05: 0.85 and 1 s reported the same breaths as before, about
        /// 0.6 s sooner on sim, but real band breaths mostly fall slower (replay picks: median 2.0 s after the peak).
        /// 1.5 s brings that to 1.1 s, at the cost of 2 slow rises in 30 recordings that 1 s never confirmed (1.2 s: 1).
        public var earlyConfirmRatio = 0.85
        public var earlyConfirmSeconds = 1.5

        public init() {}
    }

    public struct TracePoint: Sendable, Equatable {
        public var time: Double
        /// Detrended, filtered heart rate in bpm above baseline.
        public var value: Double
    }

    public var config: Config
    /// Confirms peaks by `earlyConfirmRatio` too. A scan pick only needs to know a breath happened (the choice is
    /// looked up from its start), so it needn't wait for the trace to fall to `splitDipRatio`. Not in `Config`: the
    /// engine switches it as a scan game starts and stops.
    public var earlyConfirm = false
    /// A peak at least this high (bpm) still unconfirmed after `peakConfirmSeconds` is confirmed then rather than going
    /// late. Nil: none is. Cross-off sets it to its minimum peak, as the engine switches `earlyConfirm`.
    public var confirmLateAbove: Double?
    public private(set) var sigma: Double?
    /// The σ this run's own settle measured, before any prior's clamp; nil until the settle ends.
    public private(set) var measuredSigma: Double?
    /// Share of grid samples that arrived over the stretch the settle measured σ on (0…1; gaps in the beats leave none),
    /// once it ends. A source switch before that stretch (auto starting on heart rate, then beats) doesn't count.
    public private(set) var settleCoverage: Double?
    public private(set) var trace: [TracePoint] = []
    /// Settles run again because σ came out over `maxSettleSigma`, the σ last thrown away, and settle pauses for a gap
    /// in the grid.
    public private(set) var settleRestarts = 0
    public private(set) var lastRejectedSigma: Double?
    public private(set) var settleGapPauses = 0
    private var baseline: RunningQuantile
    private var lowPass: Biquad
    private var primed = false
    private var firstTime: Double?
    private var lastTime: Double?
    private var settleValues: [Double] = []
    /// The end of the pause after the last gap (`settleGapSeconds`).
    private var settlePauseUntil = -Double.infinity
    private var settleValuesSince: Double?
    private var candidate: [TracePoint] = []
    /// Raw heart rate behind `candidate`, held back from the baseline unless the candidate turns out not to be a breath.
    private var candidateBPM: [Double] = []
    private var crossedHigh = false
    // Reporting at peaks (`reportAtPeak`): one candidate can hold several breaths, each a segment of it.
    /// Where the breath forming now starts in `candidate`: 0, or the dip after a breath already reported.
    private var segmentStart = 0
    private var segmentPeak: TracePoint?
    /// The breath forming now wasn't confirmed in time (`peakConfirmSeconds`): the rest of the candidate is measured
    /// when it closes.
    private var segmentLate = false
    /// The peak of the last breath reported from this candidate, while the trace falls back from it.
    private var reportedPeak: Double?
    /// The lowest point since that peak, and the highest since that low: a second breath has to dip and rise again.
    private var dipIndex = 0
    private var peakSinceDip: TracePoint?

    public init(config: Config = Config()) {
        self.config = config
        baseline = RunningQuantile(capacity: max(1, Int(config.baselineSeconds * config.sampleRate)))
        lowPass = .lowPass(cutoff: config.lowPassHz, sampleRate: config.sampleRate)
        sigma = config.fixedSigma.map { max($0, config.minSigma) }
    }

    /// High threshold in bpm, once the noise level is known: `thresholdSigmas` σ, no lower than `minThresholdBpm`, no
    /// higher than `maxThresholdBpm`.
    public var thresholdHigh: Double? {
        uncappedThresholdHigh.map { high in config.maxThresholdBpm.map { min(high, max($0, config.minThresholdBpm)) } ?? high }
    }

    /// The high threshold without `maxThresholdBpm`: what "much bigger than a breath that counts" is measured against,
    /// so the cap can't make a deep breath easier.
    public var uncappedThresholdHigh: Double? {
        sigma.map { max(config.thresholdSigmas * $0, config.minThresholdBpm) }
    }

    /// Adopts the best σ already in hand so a calibration (or anything else) can stop waiting: this run's settle
    /// values if there are enough, otherwise the last noisy σ that was thrown away. False when neither exists.
    public mutating func acceptBestSigma() -> Bool {
        if sigma != nil { return true }
        let measured = RobustStats.robustSigma(settleValues).map { max($0, config.minSigma) }
            ?? lastRejectedSigma.map { max($0, config.minSigma) }
        guard let measured else { return false }
        measuredSigma = measured
        sigma = measured
        settleValues = []
        settleValuesSince = nil
        return true
    }

    /// Starts the settle over from `time`, which may be in the past: what it measured so far is dropped. Nothing once
    /// the noise level is set.
    public mutating func restartSettle(at time: Double) {
        guard sigma == nil else { return }
        firstTime = time
        settleValues = []
        settleValuesSince = nil
        settlePauseUntil = -.infinity
    }

    public var thresholdLow: Double? { thresholdHigh.map { $0 * config.lowRatio } }

    /// True while the signal sits above the low threshold: a breath may be forming, so gap timers should wait.
    public var isPending: Bool { !candidate.isEmpty }

    /// True while the trace falls back after a breath that already counted at its peak (`reportAtPeak`): still
    /// pending, but nothing new is forming.
    public var isRelaxing: Bool { !candidate.isEmpty && reportedPeak != nil }

    /// True once the breath forming now went unconfirmed past `peakConfirmSeconds` (`reportAtPeak`): more like a new
    /// heart rate level than a breath, it can only count when the candidate closes.
    public var isLate: Bool { !candidate.isEmpty && segmentLate }

    /// When the breath that may be forming started (the low threshold crossing, or the dip after a breath that already
    /// counted), while one is.
    public var pendingSince: Double? {
        guard !candidate.isEmpty, reportedPeak == nil else { return nil }
        return candidate[segmentStart].time
    }

    /// How high the breath forming now has risen so far (bpm above baseline), while one is forming.
    public var pendingPeakBpm: Double? {
        guard pendingSince != nil else { return nil }
        return candidate[segmentStart...].map(\.value).max()
    }

    /// 0…1 through the quiet start; 1 once the noise level is set.
    public var settleProgress: Double {
        if sigma != nil { return 1 }
        guard let first = firstTime, let last = lastTime else { return 0 }
        // A restart can start the settle a moment ahead of the newest grid point (it's set on the engine's clock).
        return min(1, max(0, last - first) / effectiveSettleSeconds)
    }

    /// How long until breaths can count: the whole settle, or with a prior only the baseline's fill.
    public var effectiveSettleSeconds: Double {
        config.prior != nil ? config.settleSkipSeconds : config.settleSeconds
    }

    /// Feeds one grid sample of heart rate (bpm). Returns breaths that just finished, or with `reportAtPeak`, breaths
    /// whose peak was just confirmed.
    public mutating func push(time: Double, bpm: Double) -> [BreathEvent] {
        let previous = lastTime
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

        // With a prior the settle carries on after σ is set, to measure this run's own noise level.
        if sigma == nil || (config.prior != nil && measuredSigma == nil) {
            let settled = sigma != nil
            settle(point, previous: previous)
            if !settled { return [] }
        }
        guard let high = thresholdHigh else { return [] }
        let low = high * config.lowRatio

        if candidate.isEmpty {
            if value >= low {
                candidate = [point]
                candidateBPM = [bpm]
                crossedHigh = value >= high
                segmentPeak = point
            }
            return []
        }
        candidate.append(point)
        candidateBPM.append(bpm)
        if value >= high { crossedHigh = true }
        let atPeak = config.reportAtPeak ? reportPeak(high: high) : []
        let tooLong = time - candidate[0].time > config.maxEventSeconds
        guard value < low || tooLong else { return atPeak }
        // At peaks, a breath that reached the high threshold is confirmed by the time the trace falls under the low one
        // (at most half its peak), unless it fell too slowly: what's left of the candidate is then measured as a whole,
        // as without `reportAtPeak`. A breath already reported stands even if the candidate then runs too long.
        let rest = config.reportAtPeak ? (segmentLate ? Array(candidate[segmentStart...]) : []) : candidate
        let real = crossedHigh && !tooLong
        if tooLong {
            // Learn the new level, and restart the filter there so its memory of the old level can't fake a breath.
            candidateBPM.forEach { baseline.push($0) }
            if let base = baseline.value { lowPass.prime(bpm - base) }
        }
        candidate = []
        candidateBPM = []
        crossedHigh = false
        segmentStart = 0
        segmentPeak = nil
        segmentLate = false
        reportedPeak = nil
        return atPeak + (real && !rest.isEmpty ? measure(rest, high: high) : [])
    }

    /// Reports the breath forming in the open candidate once its peak is confirmed. After one counted, a second breath
    /// counts only if the trace dips and rises again by the rule `split` uses, so the same breath is never reported twice.
    private mutating func reportPeak(high: Double) -> [BreathEvent] {
        guard !segmentLate else { return [] }
        let last = candidate.count - 1
        let point = candidate[last]
        if let reported = reportedPeak {
            if point.value < candidate[dipIndex].value {
                dipIndex = last
                peakSinceDip = point
            } else if point.value > peakSinceDip?.value ?? -.infinity {
                peakSinceDip = point
            }
            guard let rise = peakSinceDip, rise.value >= high,
                  candidate[dipIndex].value < config.splitDipRatio * min(reported, rise.value) else { return [] }
            segmentStart = dipIndex
            segmentPeak = rise
            reportedPeak = nil
        } else if point.value > segmentPeak?.value ?? -.infinity {
            segmentPeak = point
        }
        guard let peak = segmentPeak, peak.value >= high else { return [] }
        let early = earlyConfirm && point.time - peak.time <= config.earlyConfirmSeconds
            && point.value < config.earlyConfirmRatio * peak.value
        let overdue = point.time - peak.time > config.peakConfirmSeconds
        let bigOverdue = overdue && confirmLateAbove.map { peak.value >= $0 } ?? false
        guard early || bigOverdue || point.value < config.splitDipRatio * peak.value else {
            if overdue { segmentLate = true }
            return []
        }
        reportedPeak = peak.value
        dipIndex = last
        peakSinceDip = point
        return event(Array(candidate[segmentStart...]), high: high).map { [$0] } ?? []
    }

    private mutating func settle(_ point: TracePoint, previous: Double?) {
        if let previous, point.time - previous > config.settleGapSeconds {
            settleGapPauses += 1
            settlePauseUntil = point.time + config.settleGapPauseSeconds
        }
        guard let first = firstTime else { return }
        let elapsed = point.time - first
        if elapsed >= config.settleSkipSeconds {
            if sigma == nil, let prior = config.prior { sigma = max(prior, config.minSigma) }
            if point.time >= settlePauseUntil {
                settleValues.append(point.value)
                if settleValuesSince == nil { settleValuesSince = point.time }
            }
        }
        if elapsed >= config.settleSeconds, settleValues.count >= 20 {
            let measured = RobustStats.robustSigma(settleValues).map { max($0, config.minSigma) }
            // A saved profile already vouches for σ (and clamps this run's own), so only a run without one measures again.
            if config.prior == nil, let measured, let limit = config.maxSettleSigma, measured > limit,
               settleRestarts < config.maxSettleRestarts {
                // Too noisy to trust: measure again. The baseline is already full, so no second skip.
                settleRestarts += 1
                lastRejectedSigma = measured
                settleValues = []
                settleValuesSince = nil
                firstTime = point.time - config.settleSkipSeconds
                return
            }
            if let measured {
                measuredSigma = measured
                let expected = (point.time - (settleValuesSince ?? point.time)) * config.sampleRate + 1
                settleCoverage = min(1, Double(settleValues.count) / expected)
            }
            if let prior = config.prior {
                if let measured {
                    let range = config.priorRange
                    sigma = max(min(measured, prior * range.upperBound), prior * range.lowerBound, config.minSigma)
                }
            } else {
                sigma = measured
            }
            settleValues = []
            settleValuesSince = nil
        }
    }

    private func measure(_ samples: [TracePoint], high: Double) -> [BreathEvent] {
        split(samples, high: high).compactMap { event($0, high: high) }
    }

    /// One breath from its stretch of the trace. Reported at the peak, the stretch ends where the peak was confirmed,
    /// so the width is only measured that far.
    private func event(_ seg: [TracePoint], high: Double) -> BreathEvent? {
        guard let sigma, let peakIndex = seg.indices.max(by: { seg[$0].value < seg[$1].value }),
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
