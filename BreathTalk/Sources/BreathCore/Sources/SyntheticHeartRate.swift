import Foundation

/// A stand-in for the band's `hr` stream, made from beats: once a second, the mean heart rate of the beats in the last
/// `smoothingSeconds`, rounded to a whole bpm the way the band reports it.
///
/// Beats are cleaned first (`BBICleaner`), as a band would before reporting a rate. How much the band smooths its own
/// `hr` isn't documented, so the window is a setting the sweep can vary.
public struct BandHREmulator: Sendable {
    public var smoothingSeconds: Double
    private var cleaner = BBICleaner()
    private var beats: [(time: Double, bpm: Double)] = []
    private var nextEmit: Double?

    public init(smoothingSeconds: Double = 2) {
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
        beats += cleaner.clean(time: time, ms: ms).map { ($0.time, 60_000 / $0.ms) }
        let keepAfter = time - max(smoothingSeconds, 1) - 1
        if let drop = beats.firstIndex(where: { $0.time >= keepAfter }), drop > 0 { beats.removeFirst(drop) }
        return out
    }

    /// The `hr` samples a run of samples would have produced, in time order.
    public static func perSecond(_ samples: [SensorSample], smoothingSeconds: Double = 2) -> [SensorSample] {
        var emulator = BandHREmulator(smoothingSeconds: smoothingSeconds)
        return samples.flatMap { emulator.push($0) }
    }

    private func rate(at time: Double) -> Double? {
        let window = beats.filter { $0.time > time - max(smoothingSeconds, 1) && $0.time <= time }
        guard !window.isEmpty else { return nil }
        return window.reduce(0) { $0 + $1.bpm } / Double(window.count)
    }
}

/// A stand-in for the band's raw PPG, made from beats: a 12.5 Hz waveform with a sharp systolic pulse and a smaller
/// dicrotic one after each beat, a slow breathing wander and noise.
public struct SyntheticPPG: Sendable {
    public struct Config: Sendable {
        public var sampleRate = 12.5
        public var amplitude = 5000.0
        /// Pulse delay after the beat, width, and the second (dicrotic) pulse's size, delay and width.
        public var systolicDelay = 0.15
        public var systolicWidth = 0.08
        public var dicroticRatio = 0.35
        public var dicroticDelay = 0.4
        public var dicroticWidth = 0.1
        public var wander = 0.3
        public var noise = 0.03
        /// Pulses point down instead of up.
        public var inverted = false
        /// Breathing's other marks on the PPG, per litre of `lungVolume`: pulse size changes by this fraction, and the
        /// baseline moves by this many pulse heights. Both 0 by default. Signs and sizes are assumptions in the range
        /// reported for respiratory-induced amplitude and intensity variation, not measured on this band.
        public var pulsePerLitre = 0.0
        public var baselinePerLitre = 0.0

        public init() {}
    }

    public let config: Config
    /// Litres above resting lung volume now, set by whoever drives the breathing (`BreathSimulation`).
    public var lungVolume = 0.0
    private var beats: [Double] = []
    private var nextIndex: Int?
    private var rng: SeededRandom

    public init(config: Config = Config(), seed: UInt64 = 1) {
        self.config = config
        rng = SeededRandom(seed: seed)
    }

    /// Feeds one sample. A beat lets the waveform advance to just before it; returns the PPG samples that became final.
    public mutating func push(_ sample: SensorSample) -> [SensorSample] {
        guard case .bbi(let time, _) = sample else { return [] }
        beats.append(time)
        if nextIndex == nil { nextIndex = Int((time * config.sampleRate).rounded(.up)) }
        if let drop = beats.firstIndex(where: { $0 > time - 3 }), drop > 0 { beats.removeFirst(drop) }
        return advance(to: time - 0.1)
    }

    /// The samples up to `time`, as a band streams them: a beat that hasn't happened yet barely touches them (its pulse
    /// starts 0.15 s after it).
    public mutating func advance(to time: Double) -> [SensorSample] {
        var out: [SensorSample] = []
        while let index = nextIndex, Double(index) / config.sampleRate <= time {
            let t = Double(index) / config.sampleRate
            out.append(.ppg(time: t, value: value(at: t)))
            nextIndex = index + 1
        }
        return out
    }

    /// The PPG samples a run of beats would have produced.
    public static func samples(_ beats: [SensorSample], config: Config = Config(), seed: UInt64 = 1) -> [SensorSample] {
        var generator = SyntheticPPG(config: config, seed: seed)
        return beats.flatMap { generator.push($0) }
    }

    private mutating func value(at t: Double) -> Double {
        func bump(_ center: Double, _ width: Double) -> Double { exp(-0.5 * pow((t - center) / width, 2)) }
        var pulse = 0.0
        for beat in beats where abs(t - beat) < 2 {
            pulse += bump(beat + config.systolicDelay, config.systolicWidth)
                + config.dicroticRatio * bump(beat + config.dicroticDelay, config.dicroticWidth)
        }
        if config.pulsePerLitre != 0 { pulse *= 1 + config.pulsePerLitre * lungVolume }
        let breathing = config.baselinePerLitre != 0 ? config.baselinePerLitre * lungVolume : 0
        let wave = pulse + breathing + config.wander * sin(2 * .pi * 0.25 * t) + config.noise * rng.gaussian()
        return (config.inverted ? -wave : wave) * config.amplitude
    }
}
