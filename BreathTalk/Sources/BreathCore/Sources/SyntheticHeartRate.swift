import Foundation

/// A stand-in for the band's `hr` stream, made from beats: once a second, the mean heart rate of the beats in the last
/// `smoothingSeconds`, rounded to a whole bpm the way the band reports it.
///
/// How much the band smooths its own `hr` isn't documented, so the window is a setting the sweep can vary.
public struct BandHREmulator: Sendable {
    public var smoothingSeconds: Double
    private var beats: [(time: Double, bpm: Double)] = []
    private var nextEmit: Double?

    public init(smoothingSeconds: Double = 4) {
        self.smoothingSeconds = smoothingSeconds
    }

    /// Feeds one sample. A beat can complete one or more whole seconds; each returns an `hr` sample for that second.
    /// Other samples pass nothing through.
    public mutating func push(_ sample: SensorSample) -> [SensorSample] {
        guard case .bbi(let time, let ms) = sample, ms > 0 else { return [] }
        var out: [SensorSample] = []
        if nextEmit == nil { nextEmit = time.rounded(.up) }
        while let due = nextEmit, due <= time {
            if let bpm = rate(at: due) { out.append(.hr(time: due, bpm: bpm.rounded())) }
            nextEmit = due + 1
        }
        beats.append((time, 60_000 / ms))
        let keepAfter = time - max(smoothingSeconds, 1) - 1
        if let drop = beats.firstIndex(where: { $0.time >= keepAfter }), drop > 0 { beats.removeFirst(drop) }
        return out
    }

    /// The `hr` samples a run of samples would have produced, in time order.
    public static func perSecond(_ samples: [SensorSample], smoothingSeconds: Double = 4) -> [SensorSample] {
        var emulator = BandHREmulator(smoothingSeconds: smoothingSeconds)
        return samples.flatMap { emulator.push($0) }
    }

    private func rate(at time: Double) -> Double? {
        let window = beats.filter { $0.time > time - max(smoothingSeconds, 1) && $0.time <= time }
        guard !window.isEmpty else { return nil }
        return window.reduce(0) { $0 + $1.bpm } / Double(window.count)
    }
}
