import Foundation
import Testing
@testable import BreathCore

/// Beats found on the Mac in raw PPG.
@Suite struct PPGTests {
    /// Steady beats at `bpm` with a little jitter, as `bbi` samples (beat times).
    private func beats(bpm: Double, from start: Double = 0, seconds: Double, seed: UInt64 = 1) -> [SensorSample] {
        var rng = SeededRandom(seed: seed)
        var out: [SensorSample] = []
        var t = start
        var last = start
        while t < start + seconds {
            t += 60 / bpm + 0.01 * rng.gaussian()
            out.append(.bbi(time: t, ms: (t - last) * 1000))
            last = t
        }
        return out
    }

    private func detect(_ ppg: [SensorSample], config: PPGBeatDetector.Config = .init()) -> (beats: [PPGBeatDetector.Beat], detector: PPGBeatDetector) {
        var detector = PPGBeatDetector(config: config)
        var found: [PPGBeatDetector.Beat] = []
        for case .ppg(let t, let v) in ppg { found += detector.push(time: t, value: v) }
        return (found, detector)
    }

    /// Each found interval against the true interval ending nearest its peak (the pulse peaks ~0.15 s after the beat).
    private func errors(_ found: [PPGBeatDetector.Beat], truth: [SensorSample]) -> [Double] {
        let times = truth.map(\.time)
        return found.compactMap { beat in
            guard let i = times.indices.min(by: { abs(times[$0] + 0.15 - beat.time) < abs(times[$1] + 0.15 - beat.time) }), i > 0,
                  abs(times[i] + 0.15 - beat.time) < 0.1 else { return nil }
            return beat.ms - (times[i] - times[i - 1]) * 1000
        }
    }

    @Test(arguments: [60.0, 90.0])
    func intervalsWithin40ms(bpm: Double) {
        let truth = beats(bpm: bpm, seconds: 60)
        let (found, detector) = detect(SyntheticPPG.samples(truth))
        let errs = errors(found, truth: truth)
        #expect(detector.polarity == .normal)
        // Everything after the warm-up and the polarity choice (about 13 s) is found.
        #expect(Double(found.count) >= 0.75 * Double(truth.count))
        #expect(errs.count == found.count)
        #expect(errs.allSatisfy { abs($0) <= 40 })
    }

    @Test func aGapIsNeverBridged() {
        let truth = beats(bpm: 75, seconds: 60)
        // Drop 3 s of PPG in the middle.
        let ppg = SyntheticPPG.samples(truth).filter { !(30..<33).contains($0.time) }
        let (found, detector) = detect(ppg)
        #expect(detector.segments == 2)
        #expect(abs(detector.coveredSeconds - (ppg.last!.time - ppg.first!.time - 3)) < 0.2)
        #expect(found.allSatisfy { $0.ms < 1000 })
        // Nothing inside the gap or the warm-up after it.
        #expect(!found.contains { (30..<35).contains($0.time) })
        #expect(found.contains { $0.time > 35 })
    }

    @Test func upsideDownPulsesAreFound() {
        let truth = beats(bpm: 70, seconds: 60)
        var config = SyntheticPPG.Config()
        config.inverted = true
        let (found, detector) = detect(SyntheticPPG.samples(truth, config: config))
        #expect(detector.polarity == .inverted)
        #expect(errors(found, truth: truth).allSatisfy { abs($0) <= 40 })
        #expect(found.count > 50)
    }

    @Test func irregularSampleTimesAreResampled() {
        let truth = beats(bpm: 80, seconds: 60)
        var rng = SeededRandom(seed: 9)
        // Samples land up to 20 ms off their 80 ms slots; a few arrive out of order and are skipped.
        let ppg = SyntheticPPG.samples(truth).map { sample -> SensorSample in
            guard case .ppg(let t, let v) = sample else { return sample }
            return .ppg(time: t + 0.02 * (Double.random(in: 0..<1, using: &rng) - 0.5), value: v)
        }
        let (found, _) = detect(ppg)
        #expect(found.count > 60)
        #expect(errors(found, truth: truth).allSatisfy { abs($0) <= 40 })
    }

    @Test func aStartupTransientDoesNotHideTheFirstBeats() {
        // The band's PPG opens with a huge decaying value (1,000,000 down to a few thousand in half a second).
        let truth = beats(bpm: 75, seconds: 40)
        var ppg = SyntheticPPG.samples(truth)
        for i in 0..<6 {
            guard case .ppg(let t, let v) = ppg[i] else { continue }
            ppg[i] = .ppg(time: t, value: v + 1_000_000 * pow(0.5, Double(i)))
        }
        let (found, _) = detect(ppg)
        #expect(found.first.map { $0.time < 16 } ?? false)
        #expect(errors(found, truth: truth).allSatisfy { abs($0) <= 40 })
    }

    @Test func ppgAloneSpellsHi() throws {
        var physiology = SyntheticPhysiology.Config()
        physiology.streams = [.ppg]
        let events = try ScriptedSource(script: "HI", physiology: physiology).allEvents()
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        let spoken = events.flatMap(engine.handle).compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
        #expect(spoken == ["hi"])
        #expect(engine.pipeline.activeSignal == .ppg)
    }
}
