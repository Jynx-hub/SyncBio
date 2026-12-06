import Foundation
import Testing
@testable import BreathCore

/// The fused breath signal (`RespiratoryFusion`) and its parts.
@Suite struct FusionTests {
    /// Steady beats as `bbi` samples.
    private func beats(bpm: Double, seconds: Double, seed: UInt64 = 1) -> [SensorSample] {
        var rng = SeededRandom(seed: seed)
        var out: [SensorSample] = []
        var t = 0.0, last = 0.0
        while t < seconds {
            t += 60 / bpm + 0.01 * rng.gaussian()
            out.append(.bbi(time: t, ms: (t - last) * 1000))
            last = t
        }
        return out
    }

    @Test func ppgBaselineTrackerMatchesTheOfflineBaseline() {
        // A gap at 30–33 s restarts both.
        let ppg = SyntheticPPG.samples(beats(bpm: 70, seconds: 60)).filter { !(30..<33).contains($0.time) }
        var tracker = PPGBaselineTracker()
        var live: [(time: Double, value: Double)] = []
        for case .ppg(let t, let v) in ppg { live += tracker.push(time: t, value: v) }
        let offline = BreathSignals.baseline(ppg)
        #expect(live.count == offline.count)
        #expect(live.count > 500)
        #expect(zip(live, offline).allSatisfy { $0.time == $1.time && $0.value == $1.value })
    }

    /// Every channel on (the default is heart rate alone).
    private var all: RespiratoryFusion.Config { .allChannels }

    /// A 10 Hz grid from `from` to `to` (seconds).
    private func grid(_ from: Double, _ to: Double) -> [Double] {
        Array(Int(from * 10)..<Int(to * 10)).map { Double($0) / 10 }
    }

    /// Heart rate swinging with a 6 s breath, plus noise.
    private func heartRate(_ t: Double, _ rng: inout SeededRandom) -> Double {
        66 + 4 * sin(2 * .pi * t / 6) + 0.3 * rng.gaussian()
    }

    @Test func fusionWithOnlyHeartRatePassesItThroughExactly() {
        var fusion = RespiratoryFusion(config: all)
        var rng = SeededRandom(seed: 3)
        var pushed: [(Double, Double)] = []
        var out: [(time: Double, bpm: Double)] = []
        for t in grid(0, 120) where !(50..<58).contains(t) {
            let bpm = heartRate(t, &rng)
            pushed.append((t, bpm))
            fusion.push(.hr, time: t, value: bpm)
            out += fusion.drain()
        }
        #expect(out.count == pushed.count)
        #expect(zip(out, pushed).allSatisfy { $0.time == $1.0 && $0.bpm == $1.1 })
    }

    /// Heart rate and a pulse channel that follows the breath inverted, run for `seconds`; the fusion afterwards.
    private func correlatedRun(seconds: Double = 120, seed: UInt64 = 5, pulse: (Double, inout SeededRandom) -> Double) -> RespiratoryFusion {
        var fusion = RespiratoryFusion(config: all)
        var rng = SeededRandom(seed: seed)
        for t in grid(0, seconds) {
            fusion.push(.hr, time: t, value: heartRate(t, &rng))
            // One pulse a second.
            if Int(t * 10) % 10 == 0 { fusion.push(.pulse, time: t, value: pulse(t, &rng)) }
            _ = fusion.drain()
        }
        return fusion
    }

    @Test func aCorrelatedChannelGainsWeightAndItsSign() {
        let fusion = correlatedRun { t, rng in 1000 - 80 * sin(2 * .pi * t / 6) + 10 * rng.gaussian() }
        let pulse = fusion.weights[.pulse] ?? 0
        let hr = fusion.weights[.hr] ?? 0
        #expect(pulse / (pulse + hr) > 0.15)
        #expect(fusion.summary.meanShare(.pulse) > 0.05)
        let channel = fusion.channel(.pulse)!
        #expect(channel.correlation < -0.5)
        // σ_hr / σ_pulse ≈ 4 / 80 = 0.05 (the held pulse steps shrink its smoothed spread a little).
        #expect(abs(channel.scale - 0.05) / 0.05 < 0.25)
    }

    @Test(arguments: [5, 6, 7] as [UInt64])
    func anUncorrelatedChannelStaysNearZero(seed: UInt64) {
        let fusion = correlatedRun(seed: seed) { _, rng in 1000 + 80 * rng.gaussian() }
        let pulse = fusion.weights[.pulse] ?? 0
        let hr = fusion.weights[.hr] ?? 0
        #expect(pulse / (pulse + hr) < 0.05)
    }

    @Test func aStalledChannelDoesntStallTheOutput() {
        var fusion = RespiratoryFusion(config: all)
        var rng = SeededRandom(seed: 7)
        var maxLag = 0.0
        var lastOut = 0.0
        for t in grid(0, 80) {
            fusion.push(.hr, time: t, value: heartRate(t, &rng))
            // The pulse stops at 40 s.
            if t < 40, Int(t * 10) % 10 == 0 { fusion.push(.pulse, time: t, value: 1000 - 80 * sin(2 * .pi * t / 6)) }
            if let last = fusion.drain().last { lastOut = last.time }
            maxLag = max(maxLag, t - lastOut)
        }
        #expect(lastOut == 79.9)
        #expect(maxLag <= RespiratoryFusion.Config().staleSeconds + 1e-9)
    }

    @Test func aReturningChannelRampsIn() {
        // The pulse channel has earned its weight, drops for 8 s, then comes back with a large offset: the ramp and
        // the running median keep the output from stepping.
        var fusion = RespiratoryFusion(config: all)
        var rng = SeededRandom(seed: 9)
        var out: [(time: Double, bpm: Double)] = []
        for t in grid(0, 150) {
            fusion.push(.hr, time: t, value: 66 + 4 * sin(2 * .pi * t / 6) + 0.3 * rng.gaussian())
            let missing = (90..<98).contains(t)
            if !missing, Int(t * 10) % 10 == 0 {
                fusion.push(.pulse, time: t, value: (t >= 98 ? 3000 : 1000) - 80 * sin(2 * .pi * t / 6))
            }
            out += fusion.drain()
        }
        let steps = zip(out, out.dropFirst()).filter { $0.0.time >= 85 }.map { abs($1.bpm - $0.bpm) }
        #expect(fusion.summary.meanShare(.pulse) > 0.05)
        // Heart rate's own noise steps it up to ~1.5 bpm; a pulse read against its old level would add ~100.
        #expect(steps.max()! < 2.5)
        #expect(out.filter { $0.time >= 85 }.allSatisfy { abs($0.bpm - 66) < 8 })
    }

    /// Symbols and decoded letters an engine with `config` gives for `events`.
    private func outputs(_ events: [SourceEvent], config: BreathTalkEngine.Config) -> [EngineOutput] {
        let engine = BreathTalkEngine(config: config)
        return events.flatMap { engine.handle($0) }.filter {
            switch $0 {
            case .symbol, .decoded: true
            default: false
            }
        }
    }

    @Test func fusedPipelineOnBeatsOnlyFindsTheSameBreaths() throws {
        let simulation = try BreathSimulation.run(script: "HI", seed: 1)
        var fused = BreathTalkEngine.Config()
        fused.fusion = RespiratoryFusion.Config()
        let plain = outputs(simulation.events, config: BreathTalkEngine.Config())
        #expect(plain.count > 5)
        #expect(outputs(simulation.events, config: fused) == plain)
    }

    @Test func aBeatGapIsCarriedByThePPGChannels() {
        // Breathing in bpm: normal 4 s breaths, and one deliberate breath at 100 s while heart rate is missing.
        func breath(_ t: Double) -> Double {
            let deliberate = (98..<106).contains(t) ? 14 * sin(.pi * (t - 98) / 8) : 0
            return 2 * sin(2 * .pi * t / 4) + deliberate
        }
        func run(fused: Bool) -> (events: [BreathEvent], gapPoints: Int) {
            var fusion = RespiratoryFusion(config: all)
            var detector = BreathEventDetector()
            var rng = SeededRandom(seed: 11)
            var events: [BreathEvent] = []
            var gapPoints = 0
            for t in grid(0, 140) {
                let gap = (94..<110).contains(t)
                let hr = 66 + breath(t) + 0.3 * rng.gaussian()
                let pulse = 1000 - 20 * breath(t) + 5 * rng.gaussian()
                var points: [(time: Double, bpm: Double)] = []
                if fused {
                    if !gap { fusion.push(.hr, time: t, value: hr) }
                    if Int(t * 10) % 10 == 0 { fusion.push(.pulse, time: t, value: pulse) }
                    points = fusion.drain()
                } else if !gap {
                    points = [(t, hr)]
                }
                for point in points {
                    if (94..<110).contains(point.time) { gapPoints += 1 }
                    events += detector.push(time: point.time, bpm: point.bpm)
                }
            }
            return (events, gapPoints)
        }
        let plain = run(fused: false)
        let fused = run(fused: true)
        #expect(plain.gapPoints == 0)
        #expect(fused.gapPoints > 140)
        #expect(!plain.events.contains { (95...112).contains($0.start) })
        #expect(fused.events.contains { (95...112).contains($0.start) })
    }

    // MARK: Simulation

    @Test func syntheticPPGModulationIsOffByDefault() {
        let truth = beats(bpm: 70, seconds: 60)
        var zero = SyntheticPPG.Config()
        zero.pulsePerLitre = 0
        zero.baselinePerLitre = 0
        #expect(SyntheticPPG.samples(truth) == SyntheticPPG.samples(truth, config: zero))

        // Lungs 3 L up from 20 to 40 s: pulses shrink.
        var config = SyntheticPPG.Config()
        config.pulsePerLitre = -0.06
        var generator = SyntheticPPG(config: config)
        var detector = PPGBeatDetector()
        var full: [Double] = [], rest: [Double] = []
        for sample in truth {
            generator.lungVolume = (20..<40).contains(sample.time) ? 3 : 0
            for case .ppg(let t, let v) in generator.push(sample) {
                for beat in detector.push(time: t, value: v) where beat.time > 10 {
                    if (22..<39).contains(beat.time) { full.append(beat.amplitude) } else if !(19..<42).contains(beat.time) { rest.append(beat.amplitude) }
                }
            }
        }
        let ratio = RobustStats.median(full)! / RobustStats.median(rest)!
        #expect(ratio < 0.9)
        #expect(ratio > 0.7)
    }

    private func fusedSim(_ script: String, seed: UInt64, missed: Double = 0, fused: Bool, every: Bool = false) throws -> [String] {
        var physiology = SyntheticPhysiology.Config()
        physiology.missedBeatRate = missed
        physiology.addBreathingPPG()
        var config = BreathTalkEngine.Config()
        if fused { config.fusion = every ? all : RespiratoryFusion.Config() }
        let events = try ScriptedSource(script: script, physiology: physiology, seed: seed, engine: config).allEvents()
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        return events.flatMap(engine.handle).compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    @Test(arguments: [1, 2, 3] as [UInt64], [false, true])
    func fusedSimDecodesHIAndYES(seed: UInt64, every: Bool) throws {
        #expect(try fusedSim("HI", seed: seed, fused: true, every: every) == ["hi"])
        #expect(try fusedSim("YES", seed: seed, fused: true, every: every) == ["yes"])
    }

    @Test func fusedSimSurvivesDroppedBeats() throws {
        var plain = 0, fused = 0
        for seed in 1...5 as ClosedRange<UInt64> {
            if try fusedSim("HELP", seed: seed, missed: 0.1, fused: false) == ["help"] { plain += 1 }
            if try fusedSim("HELP", seed: seed, missed: 0.1, fused: true) == ["help"] { fused += 1 }
        }
        print("fused sim, 10% missed beats: plain \(plain)/5, fused \(fused)/5")
        #expect(fused >= plain)
    }

    // MARK: --signal / BREATHTALK_SIGNAL

    @Test func signalParsingAcceptsFusedAndTheEnvironment() throws {
        typealias C = RespiratoryFusion.Config
        #expect(try C.parse(signal: nil, environment: [:]) == (.auto, nil))
        #expect(try C.parse(signal: "hr", environment: [:]) == (.fixed(.hr), nil))
        #expect(try C.parse(signal: "fused", environment: [:]) == (.auto, C()))
        #expect(try C.parse(signal: "fused", environment: [:]).fusion?.channels == [.hr])
        let every = try C.parse(signal: "fused", environment: ["BREATHTALK_FUSION_CHANNELS": "all"]).fusion
        #expect(every?.channels == Set(RespiratoryFusion.Channel.allCases))
        #expect(try C.parse(signal: nil, environment: ["BREATHTALK_SIGNAL": "fused"]) == (.auto, C()))
        #expect(try C.parse(signal: nil, environment: ["BREATHTALK_SIGNAL": "ppg"]) == (.fixed(.ppg), nil))
        // The flag wins over the environment.
        #expect(try C.parse(signal: "bbi", environment: ["BREATHTALK_SIGNAL": "fused"]) == (.fixed(.bbi), nil))
        let pulseOnly = try C.parse(signal: "fused", environment: ["BREATHTALK_FUSION_CHANNELS": "pulse"]).fusion
        #expect(pulseOnly?.channels == [.hr, .pulse])
        #expect(throws: RespiratoryFusion.ParseError.self) { try C.parse(signal: "fusion", environment: [:]) }
        #expect(throws: RespiratoryFusion.ParseError.self) { try C.parse(signal: nil, environment: ["BREATHTALK_SIGNAL": "x"]) }
        #expect(throws: RespiratoryFusion.ParseError.self) {
            try C.parse(signal: "fused", environment: ["BREATHTALK_FUSION_CHANNELS": "pulse,nope"])
        }
    }

    @Test func aChannelThatStartsFirstDoesntLeaveHeartRateBehind() {
        // The PPG baseline runs a second ahead of heart rate from the start: the output waits for heart rate.
        var fusion = RespiratoryFusion(config: all)
        var rng = SeededRandom(seed: 13)
        var out: [(time: Double, bpm: Double)] = []
        for t in grid(0, 60) {
            fusion.push(.baseline, time: t, value: 100 + sin(2 * .pi * t / 6))
            if t >= 1 { fusion.push(.hr, time: t - 1, value: heartRate(t - 1, &rng)) }
            out += fusion.drain()
        }
        #expect(out.count > 550)
        #expect(fusion.summary.withoutHR == 0)
    }
}

