import Foundation
import Testing
@testable import BreathCore

/// Big-breath calibration measures peaks the way the game confirms them, so the σ level it saves means the same thing
/// in the game.
///
/// The bug (2026-12-06): the late-confirm rescue (`crossOffLateConfirmBpm`) needed the game started. While calibrating
/// the game never starts, so a big breath whose heart rate falls back slowly went late in the detector and reported a
/// smaller, later peak (or none inside its window) than the same breath confirmed at the peak wait in the game.
@Suite struct CalibrationHandoffTests {
    private func engine(_ configure: (inout BreathTalkEngine.Config) -> Void, sigma: Double = 1,
                        pipeline: BreathPipeline? = nil) -> BreathTalkEngine {
        var config = BreathTalkEngine.Config()
        configure(&config)
        config.detector.fixedSigma = sigma
        return BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()), pipeline: pipeline)
    }

    private func crossOff(minPeak: Double?) -> (inout BreathTalkEngine.Config) -> Void {
        { config in
            config.mode = .game
            config.game.select = .crossoff
            config.crossOffMinPeak = minPeak
        }
    }

    private func band(_ start: Double, peak: Double, length: Double = 2.5) -> SourceEvent {
        .breath(BreathEvent(start: start, end: start + length, width: length, rise: length / 2, climb: length / 2,
                            peak: peak, origin: .detected))
    }

    private func small(_ outputs: [EngineOutput]) -> Bool {
        outputs.contains { if case .signal(.smallBreath) = $0 { true } else { false } }
    }

    // MARK: late-confirm level

    @Test func measuringConfirmsLateAtTheNormalFloorBeforeAnyGameStart() throws {
        let measuring = engine({ CrossOffOptions.applyCalibration(to: &$0) }, sigma: 3)
        #expect(!measuring.game.started)
        let level = try #require(measuring.crossOffLateConfirmBpm, "set while measuring, though the game never starts")
        #expect(level == BigBreathCalibration.normalFloor * 3 / measuring.crossOffPeakScale)

        // An inflated σ is held to the cap the same way the game holds it.
        let noisy = engine({ CrossOffOptions.applyCalibration(to: &$0) }, sigma: 16)
        #expect(noisy.crossOffPeakScale == 2)
        #expect(noisy.crossOffLateConfirmBpm == BigBreathCalibration.normalFloor * 16 / 2)
    }

    @Test func theGamePathIsUnchanged() throws {
        let waiting = engine(crossOff(minPeak: 6), sigma: 3)
        #expect(waiting.crossOffLateConfirmBpm == nil, "no rescue before the game starts")

        let playing = engine(crossOff(minPeak: 6), sigma: 3)
        _ = playing.handle(band(10, peak: 12))
        #expect(playing.game.started)
        #expect(try #require(playing.crossOffLateConfirmBpm) == 6 * 3 / playing.crossOffPeakScale)

        #expect(engine(crossOff(minPeak: nil), sigma: 3).crossOffLateConfirmBpm == nil, "no minimum, no rescue")
    }

    // MARK: calibrate, then play

    /// A raised-cosine heart-rate bump: `height` bpm over `inhale` s from `riseAt`, then back over `exhale` s.
    private struct Bump {
        var riseAt: Double
        var height: Double
        var inhale = 4.0
        var exhale: Double
    }

    /// 70 bpm with a little breathing wobble, plus the bumps.
    private func bpm(_ t: Double, _ bumps: [Bump]) -> Double {
        var value = 70 + 0.5 * sin(1.3 * t)
        for b in bumps {
            let x = t - b.riseAt
            guard x >= 0, x <= b.inhale + b.exhale else { continue }
            value += b.height * (x < b.inhale ? 0.5 - 0.5 * cos(.pi * x / b.inhale)
                                              : 0.5 + 0.5 * cos(.pi * (x - b.inhale) / b.exhale))
        }
        return value
    }

    /// Feeds band beats at their real times from `from` to `to`, ticking every 0.1 s; `each` sees every tick's outputs.
    private func feed(_ engine: BreathTalkEngine, from: Double, to: Double, beat: inout Double, _ bumps: [Bump],
                      each: (Double, [EngineOutput]) -> Void) {
        var t = from
        while t < to {
            t += 0.1
            var out: [EngineOutput] = []
            while beat <= t {
                let ms = 60_000 / bpm(beat, bumps)
                out += engine.handle(.sample(.bbi(time: beat, ms: ms)))
                beat += ms / 1000
            }
            out += engine.handle(.tick(t))
            each(t, out)
        }
    }

    /// Calibrate on the band with big breaths that fall back slowly (still high 6 s after the peak, the case that went
    /// late), then play cross-off on the same pipeline with the level it picked: a big breath starts the game, the next
    /// big breath counts as B for beat 0, and beat 1, sitting still, reads H.
    @Test func calibrateThenPlayKeepsTheSameSigma() throws {
        let band: (inout BreathTalkEngine.Config) -> Void = { config in
            CrossOffOptions.applyPhoneBandDetection(to: &config)
            config.signal = .fixed(.bbi)
        }
        let measuring = engine { band(&$0); CrossOffOptions.applyCalibration(to: &$0) }

        // Settle until 20 s (under the 30 s cap), normal for 20 s, then three 12 s big windows, each with a 20 s rest.
        var session = BigBreathCalibrationSession(timing: .init(bigWindowSeconds: 12, restSeconds: 20))
        let bigs = [41.0, 73, 105].map { Bump(riseAt: $0, height: 15, exhale: 20) }
        var beat = 0.5
        feed(measuring, from: 0, to: 140, beat: &beat, bigs) { t, out in
            session.update(now: t, settling: t < 20, outputs: out, formingPeak: measuring.crossOffFormingPeak)
        }
        #expect(!measuring.game.started)
        guard case .done(let result) = session.phase else {
            Issue.record("calibration didn't finish: \(session.phase)")
            return
        }
        #expect(session.bigPeaksSoFar.allSatisfy { $0 != nil }, "every slow-falling big breath reports inside its window")
        #expect(result.calibrated)
        #expect(BigBreathCalibration.range.contains(result.minPeak))

        // Play on the same pipeline (same σ) with the calibrated level.
        let playing = engine({ crossOff(minPeak: nil)(&$0); CrossOffOptions.applyPhoneCrossOff(to: &$0, minPeak: result.minPeak); band(&$0) },
                             pipeline: measuring.pipeline)
        #expect(playing.config.crossOffMinPeak == result.minPeak)
        let breaths = [Bump(riseAt: 143, height: 15, exhale: 6), Bump(riseAt: 156, height: 15, exhale: 6)]
        var started = false, anySmall = false
        var firstRound: [CrossOffVerdict]?
        feed(playing, from: 140, to: 180, beat: &beat, breaths) { _, out in
            if out.contains(where: { if case .game(.started) = $0 { true } else { false } }) { started = true }
            if small(out) { anySmall = true }
            if firstRound == nil, playing.game.verdicts.contains(where: { $0.beat == 1 }) { firstRound = playing.game.verdicts }
        }
        #expect(started, "the big breath starts the game")
        #expect(!anySmall, "no big breath is left out as small at the calibrated level")
        let verdicts = try #require(firstRound)
        #expect(try #require(verdicts.first { $0.beat == 0 }).symbol == .breath)
        #expect(try #require(verdicts.first { $0.beat == 1 }).symbol == .hold)
    }
}
