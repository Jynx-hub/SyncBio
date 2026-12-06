import Foundation

extension BreathSignals {
    /// The fused breath signal (`RespiratoryFusion`) made offline from recorded samples, conditioned like every other
    /// signal, so `pace-report` can score it next to its parts.
    ///
    /// The reference is the heart-rate signal with the most data (beats, the band's `hr`, or PPG beats): a paced run is
    /// short, so one source stands in for the live selector. Points go in time order (no arrival lag offline).
    public static func fused(_ samples: [SensorSample], from: Double, to: Double,
                             config: RespiratoryFusion.Config = .init()) -> (series: GridSeries, summary: RespiratoryFusion.Summary) {
        let sorted = samples.sorted { $0.time < $1.time }
        let references: [Kind] = [.beats, .hr, .ppgBeats]
        let candidates = references.map { kind in (kind, points(kind, sorted).0) }
        let reference = candidates.max { $0.1.count < $1.1.count }?.0 ?? .beats
        var inputs: [(time: Double, channel: RespiratoryFusion.Channel, value: Double)] = []
        for (kind, points) in candidates where kind == reference { inputs += points.map { ($0.time, .hr, $0.value) } }
        if reference != .ppgBeats { inputs += points(.ppgBeats, sorted).0.map { ($0.time, .ppgRate, $0.value) } }
        inputs += points(.ppgPulse, sorted).0.map { ($0.time, .pulse, $0.value) }
        inputs += baseline(sorted).map { ($0.time, .baseline, $0.value) }
        inputs.sort { $0.time < $1.time }
        var fusion = RespiratoryFusion(config: config)
        var out: [(time: Double, value: Double)] = []
        for input in inputs {
            fusion.push(input.channel, time: input.time, value: input.value)
            out += fusion.drain().map { ($0.time, $0.bpm) }
        }
        return (condition(grid(out, from: from, to: to, maxGap: 0.15)), fusion.summary)
    }

    /// Breaths a minute in a conditioned signal from `from` to `to`: its upward zero crossings, a crossing counted only
    /// once the signal has been below zero at least 1 s (so noise riding on zero doesn't count). For a slow sanity check
    /// against the band's own breathing rate (`rr`).
    public static func breathsPerMinute(_ series: GridSeries, from: Double, to: Double) -> Double? {
        var crossings = 0
        var below = 0.0
        var covered = 0.0
        for (i, value) in series.values.enumerated() {
            let t = series.time(i)
            guard t >= from, t <= to, let value else { continue }
            covered += 1 / series.rate
            if value < 0 {
                below += 1 / series.rate
            } else {
                if below >= 1 { crossings += 1 }
                below = 0
            }
        }
        return covered >= 30 ? Double(crossings) / covered * 60 : nil
    }
}
