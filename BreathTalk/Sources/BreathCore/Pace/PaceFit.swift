import Foundation

/// How well one signal followed a paced-breathing run: the lag at which it best matches the lung volume the cues asked
/// for, how closely it matches there, and, read as "how full the lungs are", whether it stays up through a held breath
/// and reads a half breath as half.
public struct PaceFit: Sendable, Equatable {
    /// Correlation with the cues' lung volume at the best lag, -1 to 1. Negative means the signal moves the other way
    /// (it can still be used, flipped).
    public var r: Double
    /// Seconds the signal trails the cues.
    public var lag: Double
    /// Signal units per full breath, and the signal at rest: `level = (signal - offset) / gain`.
    public var gain: Double
    public var offset: Double
    /// Share of the scored span with data.
    public var coverage: Double
    /// Seconds of data the fit used.
    public var seconds: Double
    /// Over the second half of the full-breath holds, the signal's level as a share of what a perfect follower reads
    /// there through the same processing (1 = it stayed up; near 0 = it sank back while the lungs stayed full).
    public var holdKept: Double?
    /// The same over the half-breath holds, times their depth (0.5 = halfway reads as halfway).
    public var halfReads: Double?

    /// Below this much data the numbers mean nothing.
    public static let minimumSeconds = 20.0

    /// Scores `series` against `timeline` from its paced start (the opening rest only settles filters) to its end,
    /// trying every lag from 0 to `maxLag`.
    ///
    /// The lung volume the cues ask for goes through the same running median and smoothing as every signal
    /// (`BreathSignals.condition`), so neither step counts against a signal, and the lag is the signal's own (plus the
    /// reaction to each cue), without the smoothing's.
    public static func fit(_ series: GridSeries, timeline: PaceTimeline, maxLag: Double = 5) -> PaceFit? {
        guard let start = timeline.start, let from = timeline.pacedStart, let to = timeline.end, to > from else { return nil }
        let reference = BreathSignals.condition(GridSeries(
            start: start, rate: series.rate,
            values: (0...Int(((to - start) * series.rate).rounded(.down))).map { timeline.volume(at: start + Double($0) / series.rate) }))
        let first = Int(((from - start) * series.rate).rounded(.up))
        var best: (lag: Double, stats: Stats)?
        for step in 0...Int((maxLag * series.rate).rounded()) {
            let lag = Double(step) / series.rate
            var stats = Stats()
            for i in first..<reference.values.count {
                guard let volume = reference.values[i], let value = series.value(at: reference.time(i) + lag) else { continue }
                stats.add(x: volume, y: value)
            }
            guard Double(stats.n) / series.rate >= minimumSeconds, let r = stats.r else { continue }
            if abs(r) > abs(best?.stats.r ?? 0) { best = (lag, stats) }
        }
        guard let best, let r = best.stats.r, let gain = best.stats.slope, gain != 0 else { return nil }
        let offset = best.stats.meanY - gain * best.stats.meanX
        let level = { (t: Double) in series.value(at: t + best.lag).map { ($0 - offset) / gain } }
        return PaceFit(r: r, lag: best.lag, gain: gain, offset: offset,
                       coverage: series.coverage(from: from + best.lag, to: to + best.lag),
                       seconds: Double(best.stats.n) / series.rate,
                       holdKept: held(level, reference: reference, timeline: timeline) { $0 >= 0.9 },
                       halfReads: held(level, reference: reference, timeline: timeline) { $0 < 0.9 })
    }

    /// Over the second half of each hold whose depth passes `depth`: the signal's level as a share of the processed
    /// cues', times the depth. Nil if no such hold had data.
    private static func held(_ level: (Double) -> Double?, reference: GridSeries, timeline: PaceTimeline,
                             depth: (Double) -> Bool) -> Double? {
        var signal = 0.0, perfect = 0.0, cueDepth = 0.0
        for entry in timeline.entries where entry.cue.kind == .hold && depth(entry.cue.depth) {
            var t = entry.time + entry.cue.seconds / 2
            while t <= entry.time + entry.cue.seconds {
                if let value = level(t), let expected = reference.value(at: t) {
                    signal += value
                    perfect += expected
                    cueDepth = entry.cue.depth
                }
                t += 1 / reference.rate
            }
        }
        return perfect > 1e-9 ? cueDepth * signal / perfect : nil
    }

    /// Running sums for a correlation and a least-squares line.
    private struct Stats {
        var n = 0
        var sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0

        mutating func add(x: Double, y: Double) {
            n += 1
            sx += x; sy += y
            sxx += x * x; syy += y * y; sxy += x * y
        }

        var meanX: Double { sx / Double(n) }
        var meanY: Double { sy / Double(n) }
        private var covariance: Double { sxy / Double(n) - meanX * meanY }
        private var varianceX: Double { sxx / Double(n) - meanX * meanX }
        private var varianceY: Double { syy / Double(n) - meanY * meanY }

        var r: Double? {
            guard n > 2, varianceX > 1e-12, varianceY > 1e-12 else { return nil }
            return covariance / (varianceX * varianceY).squareRoot()
        }

        var slope: Double? { varianceX > 1e-12 ? covariance / varianceX : nil }
    }
}
