import Foundation

/// Every band signal scored against one paced-breathing run, the best pair averaged, and what that means for steering
/// the Word Waves ball.
public struct PaceReport: Sendable {
    public struct Row: Sendable {
        public var name: String
        public var series: GridSeries
        public var fit: PaceFit?
        /// Share of the paced span with data, fitted or not.
        public var coverage: Double

        public var verdict: String {
            guard let fit else { return "too little data" }
            let r = abs(fit.r)
            if r >= PaceReport.goodR { return fit.lag <= PaceReport.fastLag ? "follows the breath" : "follows, but late" }
            return r >= PaceReport.stopR ? "weak" : "doesn't follow"
        }
    }

    /// What to build on.
    public enum Decision: Sendable, Equatable {
        /// Steer by this signal; the lane is where the ball ends.
        case endPosition(String)
        /// Steer by this signal, but it sinks during a hold, so the lane is the highest point late in the ride.
        case latePeak(String)
        /// Something follows, but not well or not fast enough to promise steering: worth a look together.
        case borderline(String)
        /// Nothing follows the breath.
        case stop
    }

    /// A signal follows the breath above this correlation, and is fast enough to steer by under this lag.
    public static let goodR = 0.6
    public static let fastLag = 1.5
    /// Below this, steering would feel broken.
    public static let stopR = 0.4
    /// A hold that keeps this much of a full breath can land the ball by where it ends.
    public static let holdKeeps = 0.6

    public var timeline: PaceTimeline
    /// One row per signal in `BreathSignals.Kind` order, then the best averaged pair if any pair was worth trying,
    /// then the fused signal (every channel on: it is there to measure them).
    public var rows: [Row]
    /// How the fused row was made: each channel's share.
    public var fusion: RespiratoryFusion.Summary?

    public static func make(samples: [SensorSample], timeline: PaceTimeline) -> PaceReport? {
        guard let start = timeline.start, let end = timeline.end, let paced = timeline.pacedStart else { return nil }
        let maxLag = 5.0
        var rows = BreathSignals.make(samples, from: start, to: end + maxLag).map { kind, series in
            Row(name: kind.rawValue, series: series, fit: PaceFit.fit(series, timeline: timeline, maxLag: maxLag),
                coverage: series.coverage(from: paced, to: end))
        }
        if let pair = bestPair(rows, timeline: timeline, maxLag: maxLag) { rows.append(pair) }
        let fused = BreathSignals.fused(samples, from: start, to: end + maxLag, config: .allChannels)
        rows.append(Row(name: "fused", series: fused.series, fit: PaceFit.fit(fused.series, timeline: timeline, maxLag: maxLag),
                        coverage: fused.series.coverage(from: paced, to: end)))
        return PaceReport(timeline: timeline, rows: rows, fusion: fused.summary)
    }

    /// The best of each pair of signals that both follow a little, each read as a level and averaged as they arrive
    /// (a live ball can't shift either back in time).
    static func bestPair(_ rows: [Row], timeline: PaceTimeline, maxLag: Double) -> Row? {
        let usable = rows.filter { abs($0.fit?.r ?? 0) >= 0.3 }
        var best: Row?
        for (i, a) in usable.enumerated() {
            for b in usable[(i + 1)...] {
                guard let fa = a.fit, let fb = b.fit else { continue }
                var series = a.series
                series.values = zip(a.series.values, b.series.values).map { va, vb in
                    guard let va, let vb else { return nil }
                    return ((va - fa.offset) / fa.gain + (vb - fb.offset) / fb.gain) / 2
                }
                guard let fit = PaceFit.fit(series, timeline: timeline, maxLag: maxLag) else { continue }
                if abs(fit.r) > abs(best?.fit?.r ?? 0) {
                    let coverage = timeline.pacedStart.flatMap { from in timeline.end.map { series.coverage(from: from, to: $0) } } ?? 0
                    best = Row(name: "\(a.name) + \(b.name)", series: series, fit: fit, coverage: coverage)
                }
            }
        }
        return best
    }

    /// The signal to steer by: the closest follower among those fast enough, else the closest follower of all.
    public var best: Row? {
        let fitted = rows.filter { $0.fit != nil }
        let fast = fitted.filter { $0.fit!.lag <= Self.fastLag && abs($0.fit!.r) >= Self.goodR }
        return (fast.isEmpty ? fitted : fast).max { abs($0.fit!.r) < abs($1.fit!.r) }
    }

    public var decision: Decision {
        guard let best, let fit = best.fit, abs(fit.r) >= Self.stopR else { return .stop }
        guard abs(fit.r) >= Self.goodR, fit.lag <= Self.fastLag else { return .borderline(best.name) }
        return (fit.holdKept ?? 0) >= Self.holdKeeps ? .endPosition(best.name) : .latePeak(best.name)
    }
}
