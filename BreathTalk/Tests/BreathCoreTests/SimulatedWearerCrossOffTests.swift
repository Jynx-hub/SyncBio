import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink

// The Bridge app's simulated wearer (Bridge/Sources/FakeBand.swift), in virtual time: synthetic physiology → band
// messages → LiveSession → a CardCrossOff round, the same path the phone's Conversation tab takes. It pins the timing the
// E2E runs rely on: a breath a moment into its beat counts for that beat, and quiet breathing reads as a hold.
private struct Wearer {
    var body: SyntheticPhysiology
    var hr: BandHREmulator
    var ppg: SyntheticPPG
    var rng: SeededRandom
    var nextNormal = 2.0
    var lastDeliberate = -100.0
    var acted = Set<String>()
    var window: ClosedRange<Double>
    var depth: Double
    var inhale: Double
    var log: [String] = []

    init(seed: UInt64, noise: Double, window: ClosedRange<Double>, depth: Double, inhale: Double, heartLag: Double = 1.2,
         ppgRate: Double = 25) {
        var rng = SeededRandom(seed: seed)
        var config = SyntheticPhysiology.Config()
        config.noise = noise
        config.heartLag = heartLag
        body = SyntheticPhysiology(config: config, rng: &rng)
        self.rng = rng
        hr = BandHREmulator(smoothingSeconds: config.hrSmoothingSeconds)
        var p = SyntheticPPG.Config()
        p.sampleRate = ppgRate; p.pulsePerLitre = -0.06; p.baselinePerLitre = 0.15
        ppg = SyntheticPPG(config: p, seed: seed)
        self.window = window; self.depth = depth; self.inhale = inhale
    }

    var time: Double { body.time }
    mutating func deliberate(_ why: String) {
        log.append(String(format: "%6.2f breathe %@", time, why))
        body.startBreath(inhale: inhale, depth: depth, deliberate: true)
        lastDeliberate = time
        nextNormal = time + 7
    }
    mutating func normalIfDue() {
        guard time >= nextNormal else { return }
        if body.isInhaling || time - lastDeliberate < 6 { nextNormal = time + 1; return }
        body.startBreath(inhale: 1.4, depth: 0.4, deliberate: false)
        nextNormal = time + 3.6 + Double.random(in: 0...1.2, using: &rng)
    }
    mutating func step() -> [BridgeMessage] {
        ppg.lungVolume = body.volume
        var out: [BridgeMessage] = []
        func stamp(_ t: Double) -> Int64 { 1_700_000_000_000 + Int64((t * 1000).rounded()) }
        func send(_ s: SensorSample) {
            switch s {
            case .bbi(let t, let ms): out.append(.bbi(t: stamp(t), ms: Int(ms.rounded())))
            case .ppg(let t, let v): out.append(.ppg(t: stamp(t), value: v))
            case .snr(let t, let db): out.append(.snr(t: stamp(t) / 1000, db: db))
            case .hr(let t, let bpm): out.append(.hr(t: stamp(t) / 1000, bpm: Int(bpm.rounded())))
            }
        }
        for s in body.advance(rng: &rng) {
            send(s)
            if case .bbi = s {
                for h in hr.push(s) { send(h) }
                for w in ppg.push(s) { send(w) }
            }
        }
        return out
    }
}

private func trial(seed: UInt64, target: Int, count: Int = 4, window: ClosedRange<Double>, depth: Double = 3.2,
                   inhale: Double = 2.0, heartLag: Double = 1.2, ppgRate: Double = 25,
                   latency: Double = 0, minPeak: (Double?) -> Double = { _ in CrossOffOptions.defaultMinPeak })
    -> (ok: Bool, picked: Int?, log: [String]) {
    var w = Wearer(seed: seed, noise: 1, window: window, depth: depth, inhale: inhale, heartLag: heartLag, ppgRate: ppgRate)
    var queued: [(at: Double, m: BridgeMessage)] = []
    var session = LiveSession()
    var pipeline = CardCrossOff.makePipeline()
    let cards = (0..<count).map { ConversationCard(slot: $0 + 1, code: ConversationExchange.slotCodes[$0], text: "Card \($0)", source: "rules") }
    var round: CardCrossOff?
    var picked: Int?
    var lastMsg = ""
    let armAt = 40.0
    while w.time < 200, picked == nil {
        let now = w.time
        if round == nil, now >= armAt {
            round = CardCrossOff(cards: cards, minPeak: minPeak(pipeline.detector.sigma), pipeline: pipeline)
            round!.handle(.tick(now))
        }
        if let r = round {
            let st = r.state
            if !st.settling {
                if !st.started {
                    if now - w.lastDeliberate >= 9, w.acted.insert("start:\(Int(now / 12))").inserted { w.deliberate("start") }
                } else if let beat = st.beat, let f = st.beatFraction, window.contains(f) {
                    let code = r.assignments[target].code
                    if code.indices.contains(beat), w.acted.insert("b:\(beat)").inserted {
                        if code[beat] == .breath { w.deliberate("beat \(beat) B") } else { w.log.append(String(format: "%6.2f hold beat %d", now, beat)) }
                    }
                }
            }
        }
        w.normalIfDue()
        queued += w.step().map { (w.time + latency, $0) }
        let due = queued.filter { $0.at <= w.time }
        queued.removeAll { $0.at <= w.time }
        for (at, m) in due {
            for e in session.receive(m, at: at) {
                if let r = round {
                    let u = r.handle(e)
                    if let p = u.picked { picked = r.assignments.firstIndex { $0.slot == p.slot } }
                    if let msg = u.message, msg != lastMsg { lastMsg = msg; w.log.append(String(format: "%6.2f   app: %@", w.time, msg)) }
                } else if case .sample(let s) = e { _ = pipeline.ingest(s) }
            }
        }
        if let r = round {
            let u = r.handle(.tick(w.time))
            if let p = u.picked { picked = r.assignments.firstIndex { $0.slot == p.slot } }
            if let msg = u.message, msg != lastMsg { lastMsg = msg; w.log.append(String(format: "%6.2f   app: %@", w.time, msg)) }
        }
    }
    return (picked == target, picked, w.log)
}

@Suite struct SimulatedWearerCrossOffTests {
    @Test func breathingMidBeatPicksEveryCard() {
        var misses: [String] = []
        for seed in 1...6 {
            for target in 0..<4 {
                let result = trial(seed: UInt64(seed), target: target, window: 0.2...0.5)
                if !result.ok { misses.append("seed \(seed) card \(target) → \(result.picked.map(String.init) ?? "none")") }
            }
        }
        #expect(misses.isEmpty, "\(misses)")
    }

    /// At the very start of a beat the 0.5 s look-back can put the breath in the beat before: why the wearer waits.
    @Test func breathingAtTheBeatsEdgeCanMissIt() {
        let results = (1...6).flatMap { seed in (0..<4).map { trial(seed: UInt64(seed), target: $0, window: 0.0...0.35).ok } }
        #expect(results.contains(false))
    }
}

// One band feeds every tab on the phone, and only the tab on screen may act on it (`BridgeModel.tabChanged`). These pin
// the two engine calls that make that safe: `settle` for an off-screen tab, `pause` for the moment it goes away.
@Suite struct OffScreenBandTests {
    private static let cards = (0..<4).map {
        ConversationCard(slot: $0 + 1, code: ConversationExchange.slotCodes[$0], text: "Card \($0)", source: "rules")
    }

    /// The wearer picks card 1 on the round on screen. A second round on the same band, off screen, only settles: its
    /// σ comes out the same, but the start breath and the beats never reach it, so it never starts or picks.
    @Test func anOffScreenRoundSettlesButNeverActs() {
        var w = Wearer(seed: 3, noise: 1, window: 0.2...0.5, depth: 3.2, inhale: 2.0)
        var session = LiveSession()
        let onScreen = CardCrossOff(cards: Self.cards, pipeline: CardCrossOff.makePipeline())!
        let offScreen = CardCrossOff(cards: Self.cards, pipeline: CardCrossOff.makePipeline())!
        let target = 1
        var picked: Int?
        while w.time < 200, picked == nil {
            let st = onScreen.state
            if !st.settling {
                if !st.started {
                    if w.time - w.lastDeliberate >= 9, w.acted.insert("start:\(Int(w.time / 12))").inserted { w.deliberate("start") }
                } else if let beat = st.beat, let f = st.beatFraction, w.window.contains(f) {
                    let code = onScreen.assignments[target].code
                    if code.indices.contains(beat), w.acted.insert("b:\(beat)").inserted, code[beat] == .breath { w.deliberate("B") }
                }
            }
            w.normalIfDue()
            for m in w.step() {
                for e in session.receive(m, at: w.time) {
                    if let p = onScreen.handle(e).picked { picked = onScreen.assignments.firstIndex { $0.slot == p.slot } }
                    if case .sample(let s) = e { offScreen.engine.settle(s) }
                }
            }
            if let p = onScreen.handle(.tick(w.time)).picked { picked = onScreen.assignments.firstIndex { $0.slot == p.slot } }
        }
        #expect(picked == target, "\(w.log)")
        let onSigma = onScreen.engine.pipeline.detector.sigma, offSigma = offScreen.engine.pipeline.detector.sigma
        #expect(offSigma != nil)
        if let onSigma, let offSigma { #expect(abs(onSigma - offSigma) / onSigma < 0.01) }
        #expect(!offScreen.state.started)
        #expect(offScreen.state.inputs.isEmpty)
        #expect(offScreen.pickedSlot == nil)
    }

    /// A started round left alone fills its beats with holds and picks a card: what returning to a tab after a while
    /// would do. Paused when its tab goes away, it waits for its own start instead and picks nothing, then starts again
    /// on Go.
    @Test func aPausedRoundPicksNothingWhenItsTabComesBack() {
        func settledRound() -> (CardCrossOff, Double) {
            var w = Wearer(seed: 5, noise: 1, window: 0.2...0.5, depth: 3.2, inhale: 2.0)
            var session = LiveSession()
            let round = CardCrossOff(cards: Self.cards, pipeline: CardCrossOff.makePipeline())!
            while w.time < 120, w.time < 10 || round.state.settling {
                w.normalIfDue()
                for m in w.step() { for e in session.receive(m, at: w.time) { _ = round.handle(e) } }
                _ = round.handle(.tick(w.time))
            }
            #expect(!round.state.settling)
            round.go()
            #expect(round.state.started)
            return (round, w.time)
        }

        let (leftAlone, t0) = settledRound()
        var pickedAlone: Int?
        for step in 1...600 where pickedAlone == nil { pickedAlone = leftAlone.handle(.tick(t0 + Double(step) * 0.05)).picked?.slot }
        #expect(pickedAlone != nil, "the hazard this guards against: unattended beats read as holds and pick")

        let (paused, t1) = settledRound()
        #expect(paused.engine.pause() == [.game(.stopped)])
        #expect(!paused.state.started)
        var pickedPaused: Int?
        for step in 1...600 where pickedPaused == nil { pickedPaused = paused.handle(.tick(t1 + Double(step) * 0.05)).picked?.slot }
        #expect(pickedPaused == nil)
        #expect(!paused.state.started)
        #expect(paused.engine.pause().isEmpty, "pausing twice does nothing")
        paused.go()
        #expect(paused.state.started)
        #expect(paused.state.beat == 0)
    }
}

// The real band (2026-12-06): 12.5 Hz PPG, ~1 s late, and a heart that answers a breath seconds after it. Calibrated
// on that timing, then picking: before the fixes (a calibration that found too few big breaths left the old 6σ default, and
// the level leaned toward big breaths) this picked 18/48 at a 3 s heart lag; after, 35/48. Most misses left are a start
// breath shown so late (8.5–12 s) that the wearer breathed again and that breath read as beat 0's.
@Suite struct RealBandPickTests {
    @Test func calibratedPicksWorkOnTheRealBandsTiming() {
        var ok = 0, n = 0
        var misses: [String] = []
        for seed in 1...12 {
            var calibration = PhoneCalibrationRun()
            calibration.ppgRate = 12.5; calibration.heartLag = 3; calibration.latency = 1
            let run = calibration.run(seed: UInt64(seed))
            guard let level = run.result?.minPeak, let sCal = run.sigma else { misses.append("seed \(seed) uncalibrated"); continue }
            for target in 0..<4 {
                n += 1
                let t = trial(seed: UInt64(seed), target: target, window: 0.2...0.5, heartLag: 3, ppgRate: 12.5, latency: 1,
                              minPeak: { sigma in sigma.map { level * sCal / $0 } ?? level })
                if t.ok { ok += 1 } else { misses.append("seed \(seed) card \(target) → \(t.picked.map(String.init) ?? "none")") }
            }
        }
        #expect(n == 48)
        #expect(ok >= 33, "\(ok)/\(n): \(misses.joined(separator: ", "))")
    }
}
