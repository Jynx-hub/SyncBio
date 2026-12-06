import Foundation

/// The PPG's slow part (under 0.5 Hz), live: the streaming twin of `BreathSignals.baseline`, for the fused breath
/// signal (`RespiratoryFusion`). Blood volume under the sensor shifts with the pressure in the chest, so breathing moves
/// it.
///
/// On the PPG detector's 12.5 Hz grid: linear interpolation between samples, a 0.5 Hz low-pass, restarted (with a 2 s
/// warm-up whose points are dropped) after any gap over 1 s, since the band's PPG opens each stretch with a filter
/// transient. No high-pass: it would drain a held breath away; the fusion takes the drift off with a running median.
public struct PPGBaselineTracker: Sendable {
    public let sampleRate: Double
    public let cutoff: Double
    public let maxGap: Double
    public let warmUpSeconds: Double
    private var last: (time: Double, value: Double)?
    private var stretchStart = 0.0
    private var nextIndex = 0
    private var lowPass: Biquad
    private var primed = false

    public init(sampleRate: Double = PPGBeatDetector.Config().sampleRate, cutoff: Double = 0.5, maxGap: Double = 1,
                warmUpSeconds: Double = 2) {
        self.sampleRate = sampleRate
        self.cutoff = cutoff
        self.maxGap = maxGap
        self.warmUpSeconds = warmUpSeconds
        lowPass = .lowPass(cutoff: cutoff, sampleRate: sampleRate)
    }

    /// Feeds one raw PPG sample. Returns the baseline points that became final.
    public mutating func push(time: Double, value: Double) -> [(time: Double, value: Double)] {
        guard value.isFinite else { return [] }
        guard let prev = last, time - prev.time <= maxGap else {
            last = (time, value)
            stretchStart = time
            nextIndex = Int((time * sampleRate).rounded(.up))
            primed = false
            return []
        }
        guard time > prev.time else { return [] }
        last = (time, value)
        var out: [(time: Double, value: Double)] = []
        while Double(nextIndex) / sampleRate <= time {
            let t = Double(nextIndex) / sampleRate
            let raw = prev.value + (t - prev.time) / (time - prev.time) * (value - prev.value)
            nextIndex += 1
            if !primed {
                lowPass.prime(raw)
                primed = true
            }
            let y = lowPass.process(raw)
            if t - stretchStart >= warmUpSeconds { out.append((t, y)) }
        }
        return out
    }
}
