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

    init(seed: UInt64, noise: Double, window: ClosedRange<Double>, depth: Double, inhale: Double) {
        var rng = SeededRandom(seed: seed)
        var config = SyntheticPhysiology.Config()
        config.noise = noise
        body = SyntheticPhysiology(config: config, rng: &rng)
        self.rng = rng
        hr = BandHREmulator(smoothingSeconds: config.hrSmoothingSeconds)
        var p = SyntheticPPG.Config()
        p.sampleRate = 25; p.pulsePerLitre = -0.06; p.baselinePerLitre = 0.15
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
                   inhale: Double = 2.0) -> (ok: Bool, picked: Int?, log: [String]) {
    var w = Wearer(seed: seed, noise: 1, window: window, depth: depth, inhale: inhale)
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
            round = CardCrossOff(cards: cards, pipeline: pipeline)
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
        for m in w.step() {
            for e in session.receive(m, at: w.time) {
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
