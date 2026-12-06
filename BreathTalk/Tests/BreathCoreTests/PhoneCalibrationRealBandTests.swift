import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink

/// The phone's big-breath calibration (`CalibrationModel`) offline: the band pipeline with the phone's detection, the
/// calibration engine and session, and a simulated wearer who takes one big breath a moment after each cue. The session
/// runs on the wall clock (body time); band messages reach the phone `latency` seconds late, as the real band's do.
struct PhoneCalibrationRun {
    var ppgRate = 25.0
    var heartLag = 1.2
    var bpmPerLitre = 7.0
    var noise = 1.0
    var ppgNoise = 0.03
    var latency = 0.0
    var reaction = 1.0
    var inhale = 2.0
    var depth = 3.2
    var timing = BigBreathCalibrationSession.Timing()

    func run(seed: UInt64) -> (found: Int, result: BigBreathCalibration.Result?, sigma: Double?, log: [String]) {
        var rng = SeededRandom(seed: seed)
        var pc = SyntheticPhysiology.Config(); pc.noise = noise; pc.heartLag = heartLag; pc.bpmPerLitre = bpmPerLitre
        var body = SyntheticPhysiology(config: pc, rng: &rng)
        var p = SyntheticPPG.Config(); p.sampleRate = ppgRate; p.pulsePerLitre = -0.06; p.baselinePerLitre = 0.15; p.noise = ppgNoise
        var ppg = SyntheticPPG(config: p, seed: seed)
        var hr = BandHREmulator(smoothingSeconds: pc.hrSmoothingSeconds)
        var config = BreathTalkEngine.Config()
        config.mode = .game
        CrossOffOptions.applyPhoneBandDetection(to: &config)
        CrossOffOptions.applyCalibration(to: &config)
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        engine.prepareShortCalibrationSettle()
        var session = BigBreathCalibrationSession(timing: timing)
        var live = LiveSession()
        var pending: [(at: Double, m: BridgeMessage)] = []
        var log: [String] = []
        var nextNormal = 2.0, lastDeliberate = -100.0
        var cued = Set<Int>(); var cueAt: [Int: Double] = [:]
        func stamp(_ t: Double) -> Int64 { 1_700_000_000_000 + Int64((t * 1000).rounded()) }
        while body.time < 300 {
            if case .done(let r) = session.phase { return (session.bigPeaksSoFar.compactMap { $0 }.count, r, engine.pipeline.detector.sigma, log) }
            let now = body.time
            if case .big(let i, _) = session.phase, !cued.contains(i) {
                cued.insert(i); cueAt[i] = now
            }
            for (i, t) in cueAt where now >= t + reaction && !cued.contains(100 + i) {
                cued.insert(100 + i)
                body.startBreath(inhale: inhale, depth: depth, deliberate: true); lastDeliberate = now; nextNormal = now + 7
                log.append(String(format: "%6.1f big %d", now, i))
            }
            if now >= nextNormal {
                if body.isInhaling || now - lastDeliberate < 6 { nextNormal = now + 1 } else {
                    body.startBreath(inhale: 1.4, depth: 0.4, deliberate: false)
                    nextNormal = now + 3.6 + Double.random(in: 0...1.2, using: &rng)
                }
            }
            ppg.lungVolume = body.volume
            for s in body.advance(rng: &rng) {
                func send(_ s: SensorSample) {
                    switch s {
                    case .bbi(let t, let ms): pending.append((t + latency, .bbi(t: stamp(t), ms: Int(ms.rounded()))))
                    case .ppg(let t, let v): pending.append((t + latency, .ppg(t: stamp(t), value: v)))
                    case .snr(let t, let db): pending.append((t + latency, .snr(t: stamp(t) / 1000, db: db)))
                    case .hr(let t, let bpm): pending.append((t + latency, .hr(t: stamp(t) / 1000, bpm: Int(bpm.rounded()))))
                    }
                }
                send(s)
                if case .bbi = s { for h in hr.push(s) { send(h) }; for w in ppg.push(s) { send(w) } }
            }
            let due = pending.filter { $0.at <= now }; pending.removeAll { $0.at <= now }
            var outs: [EngineOutput] = []
            for d in due { for e in live.receive(d.m, at: d.at) { outs += engine.handle(e) } }
            outs += engine.handle(.tick(now))
            for o in outs { if case .signal(.smallBreath(let pk, _)) = o {
                var ph = "\(session.phase)"; if let r = ph.range(of: "(") { ph = String(ph[..<r.lowerBound]) }
                log.append(String(format: "%6.1f peak %.1fσ during %@", now, pk, ph)) } }
            // The app opens calibration on the Game's warm band pipeline: start the session once σ exists.
            if engine.pipeline.detector.sigma == nil { continue }
            session.update(now: now, settling: false, outputs: outs, formingPeak: engine.crossOffFormingPeak)
        }
        return (session.bigPeaksSoFar.compactMap { $0 }.count, nil, engine.pipeline.detector.sigma, log)
    }
}

// On Steven's iPhone with the real band, Calibrate got only 1 of its 3 big breaths. The real band's PPG comes at 12.5 Hz
// and about a second late, and a real heart answers a big breath slowly: the peak reported 9–14 s after the cue, after
// the 8 s window had closed. A peak reported in the rest that follows was dropped, and the last breath had no rest at
// all. Both now count for the breath just taken.
@Suite struct PhoneCalibrationRealBandTests {
    /// The real band's timing: 12.5 Hz PPG, a slow heart (5 s lag), messages a second late.
    private static let realBand: PhoneCalibrationRun = {
        var run = PhoneCalibrationRun()
        run.ppgRate = 12.5
        run.heartLag = 5
        run.latency = 1
        return run
    }()

    @Test func everyBigBreathCountsOnTheRealBandsTiming() {
        let found = (1...10).map { Self.realBand.run(seed: UInt64($0)).found }
        #expect(found.allSatisfy { $0 >= BigBreathCalibration.minBigBreaths }, "\(found)")
        #expect(found.filter { $0 == 3 }.count >= 9, "\(found)")
    }

    @Test func theSimulatedBandStillFindsAllThree() {
        let found = (1...10).map { PhoneCalibrationRun().run(seed: UInt64($0)).found }
        #expect(found.allSatisfy { $0 == 3 }, "\(found)")
    }
}

