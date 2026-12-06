import Foundation

/// Turns irregular beats (or heart-rate readings) into instantaneous heart rate on a fixed grid by linear interpolation.
/// Causal: a grid point is emitted only once the beat after it has arrived.
public struct BeatResampler: Sendable {
    public let rate: Double
    /// Beats further apart than this are a dropout; the grid jumps over it instead of drawing a line across it.
    public let maxGap: Double
    private var last: (time: Double, bpm: Double)?
    private var nextIndex: Int?

    public init(rate: Double = 10, maxGap: Double = 5) {
        self.rate = rate
        self.maxGap = maxGap
    }

    public mutating func push(time: Double, ms: Double) -> [(time: Double, bpm: Double)] {
        push(time: time, bpm: 60_000 / ms)
    }

    /// The same for a heart-rate reading (the band's once-a-second `hr`) instead of a beat.
    public mutating func push(time: Double, bpm: Double) -> [(time: Double, bpm: Double)] {
        defer { if last.map({ time > $0.time }) ?? true { last = (time, bpm) } }
        guard let prev = last, time - prev.time <= maxGap else {
            nextIndex = Int((time * rate).rounded(.up))
            return []
        }
        guard time > prev.time, var index = nextIndex else { return [] }
        var out: [(time: Double, bpm: Double)] = []
        while Double(index) / rate <= time {
            let t = Double(index) / rate
            let f = (t - prev.time) / (time - prev.time)
            out.append((t, prev.bpm + f * (bpm - prev.bpm)))
            index += 1
        }
        nextIndex = index
        return out
    }
}
