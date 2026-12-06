import Foundation

/// Deterministic random numbers (SplitMix64), so a seed reproduces a run exactly.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Standard normal sample (Box–Muller).
    public mutating func gaussian() -> Double {
        let u1 = Double.random(in: Double.ulpOfOne..<1, using: &self)
        let u2 = Double.random(in: 0..<1, using: &self)
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
    }

    public mutating func chance(_ p: Double) -> Bool {
        p > 0 && Double.random(in: 0..<1, using: &self) < p
    }
}

/// One breath. Depth is litres above resting lung volume.
public struct ScheduledBreath: Sendable, Equatable {
    public var start: Double
    public var inhale: Double
    public var depth: Double
    public var deliberate: Bool
}

/// A beat model of how breathing moves heart rate, stepped forward in time, for testing detection without the band.
///
/// Heart rate follows lung volume through a short lag (respiratory sinus arrhythmia): about 7 bpm per litre, so a
/// normal 0.5 L breath swings it 3–4 bpm and a deliberate 3 L breath about 20 bpm. Mayer waves (0.1 Hz), beat jitter
/// and missed beats are layered on top.
public struct SyntheticPhysiology: Sendable {
    public struct Config: Sendable {
        public var restingBPM = 66.0
        public var bpmPerLitre = 7.0
        /// Lag from lung volume to heart rate.
        public var heartLag = 1.2
        /// Passive exhale time constant.
        public var exhaleTau = 1.0
        /// 0 = clean, 1 = typical, 2+ = hard. Scales beat jitter and Mayer waves.
        public var noise = 1.0
        /// Chance that a beat is missed, so one reported interval spans two beats.
        public var missedBeatRate = 0.0
        public var snrDb = 10.0
        /// Which of the band's heart streams the simulation reports: beats, the once-a-second heart rate made from
        /// them (`BandHREmulator`), raw PPG (`SyntheticPPG`), or any mix.
        public var streams: Set<HeartSignal> = [.bbi]
        /// How much the simulated band smooths its `hr` stream.
        public var hrSmoothingSeconds = 2.0
        /// Breathing's marks on the simulated PPG (`SyntheticPPG.Config.pulsePerLitre`, `baselinePerLitre`); 0 leaves
        /// it as before.
        public var ppgPulsePerLitre = 0.0
        public var ppgBaselinePerLitre = 0.0

        public init() {}
    }

    public static let step = 0.05

    public let config: Config
    public private(set) var time = 0.0
    public private(set) var current: ScheduledBreath?
    private var volumeAtStart = 0.0
    private var lagged = 0.0
    private let mayerPhase: Double
    private var lastBeat = 0.0
    private var nextBeat: Double
    private var carried = 0.0
    private var nextSNR = 1.0

    public init(config: Config = Config(), rng: inout SeededRandom) {
        self.config = config
        mayerPhase = Double.random(in: 0..<(2 * .pi), using: &rng)
        nextBeat = 60 / config.restingBPM
    }

    /// Lung volume now.
    public var volume: Double { volume(at: time) }

    /// True while the current breath is still filling the lungs.
    public var isInhaling: Bool {
        current.map { time < $0.start + $0.inhale } ?? false
    }

    public mutating func startBreath(inhale: Double, depth: Double, deliberate: Bool) {
        volumeAtStart = volume(at: time)
        current = ScheduledBreath(start: time, inhale: inhale, depth: depth, deliberate: deliberate)
    }

    /// Advances one step and returns any beats and SNR readings that fell inside it.
    public mutating func advance(rng: inout SeededRandom) -> [SensorSample] {
        let dt = Self.step
        time += dt
        lagged += (volume(at: time) - lagged) * dt / config.heartLag
        var out: [SensorSample] = []
        while nextBeat <= time {
            let beat = nextBeat
            let interval = beat - lastBeat
            lastBeat = beat
            let hr = config.restingBPM + config.bpmPerLitre * lagged + 1.5 * config.noise * sin(2 * .pi * 0.1 * beat + mayerPhase)
            nextBeat = beat + min(2.0, max(0.3, 60 / hr + rng.gaussian() * 0.012 * config.noise))
            if carried == 0, rng.chance(config.missedBeatRate) {
                carried = interval
                continue
            }
            out.append(.bbi(time: beat, ms: (interval + carried) * 1000))
            carried = 0
        }
        if time >= nextSNR {
            out.append(.snr(time: nextSNR, db: config.snrDb + rng.gaussian() * 0.5))
            nextSNR += 1
        }
        return out
    }

    /// A steady-flow inhale from the volume the breath started at (a deliberate "count to five" fills at an even rate),
    /// then a passive exponential exhale.
    private func volume(at t: Double) -> Double {
        guard let breath = current else { return 0 }
        let x = (t - breath.start) / breath.inhale
        if x < 1 { return volumeAtStart + (breath.depth - volumeAtStart) * max(0, x) }
        return breath.depth * exp(-(t - breath.start - breath.inhale) / config.exhaleTau)
    }
}

extension SyntheticPhysiology.Config {
    /// Streams raw PPG too, with breathing's marks on it, for the fused signal (`--signal fused`): a 3 L deliberate
    /// breath shrinks pulses 18% (a 0.5 L normal one 3%) and lifts the baseline 0.45 pulse heights. Assumed values in
    /// the range the literature reports, not measured on the band.
    public mutating func addBreathingPPG() {
        streams.insert(.ppg)
        ppgPulsePerLitre = -0.06
        ppgBaselinePerLitre = 0.15
    }
}
