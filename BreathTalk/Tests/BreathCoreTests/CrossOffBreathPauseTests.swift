import Foundation
import Testing
@testable import BreathCore

/// Cross-off on the band: a big breath that holds (pauses) the beat while it forms is counted for that beat.
///
/// The bug (2026-12-06, phone, band PPG): the beat paused while a big breath formed ("reading…"), started again as the
/// user breathed out, and the beat still read H. Reproduced below, failing before the fix:
/// - A big breath whose heart rate falls back slowly (still over 0.6 of its peak 6 s after it) went late in the
///   detector: `crossOffForming` turned nil, the beat ran on mid-exhale and read H, and the breath only turned up once
///   the candidate closed, long after its beat was judged.
@Suite struct CrossOffBreathPauseTests {
    private struct Run {
        var verdict: CrossOffVerdict?
        var held = false
        var small = false
    }

    /// The phone's cross-off (7 s beats, 5σ minimum peak) on band beats with σ known (1 bpm). Go at 40 s once the
    /// baseline has filled, so beat 0 is [40, 47). Heart rate sits at 70 bpm with a little breathing wobble; a breath
    /// is a raised-cosine rise of `height` bpm over `inhale` s from `riseAt`, then a fall over `exhale` s. Beats are
    /// fed at their real times (one per beat interval) and the engine ticks every 0.1 s, until beat 0's verdict and at
    /// least 60 s (so a small breath judged after its beat is still seen).
    private func run(height: Double, riseAt: Double = 44, inhale: Double = 4, exhale: Double) -> Run {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = .crossoff
        CrossOffOptions.applyPhoneCrossOff(to: &config)
        config.signal = .fixed(.bbi)
        config.detector.fixedSigma = 1
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        func bpm(_ t: Double) -> Double {
            let x = t - riseAt
            let bump = x < 0 || x > inhale + exhale ? 0
                : x < inhale ? 0.5 - 0.5 * cos(.pi * x / inhale)
                : 0.5 + 0.5 * cos(.pi * (x - inhale) / exhale)
            return 70 + height * bump + 0.5 * sin(1.3 * t)
        }
        var result = Run()
        var tick = 0, beat = 0.5
        while result.verdict == nil || tick < 600, tick < 1200 {
            tick += 1
            let t = Double(tick) / 10
            while beat <= t {
                let ms = 60_000 / bpm(beat)
                let out = engine.handle(.sample(.bbi(time: beat, ms: ms)))
                if out.contains(where: { if case .signal(.smallBreath) = $0 { true } else { false } }) { result.small = true }
                beat += ms / 1000
            }
            _ = engine.handle(.tick(t))
            if tick == 400 { _ = engine.start() }
            if engine.game.beats?.clock.heldAt != nil { result.held = true }
            if result.verdict == nil { result.verdict = engine.game.verdicts.first { $0.beat == 0 } }
        }
        return result
    }

    /// Before the fix: held from 45.9 s, went late at ~56 s (peak + 6 s, mid-exhale), and beat 0 read H.
    @Test func aBigBreathThatHeldTheBeatCountsEvenWhenItFallsBackSlowly() throws {
        let run = run(height: 15, exhale: 20)
        #expect(run.held, "the breath holds the beat while it forms")
        let verdict = try #require(run.verdict)
        #expect(verdict.symbol == .breath)
        #expect(verdict.breaths == 1)
        #expect(Set(verdict.crossedOff) == ["Help", "Water"], "the options whose first beat is H are crossed off")
        #expect(!run.small)
    }

    @Test func aBigBreathThatFallsBackQuicklyCountsAsBefore() throws {
        let run = run(height: 15, exhale: 6)
        #expect(run.held)
        let verdict = try #require(run.verdict)
        #expect(verdict.symbol == .breath)
        #expect(Set(verdict.crossedOff) == ["Help", "Water"])
    }

    /// A 4.5σ breath (over the 4 bpm detection threshold, under the 5σ minimum) may hold the beat while it rises (it
    /// can't be told from a big one yet), but is dropped as small, so the beat reads H.
    @Test func aBreathTooSmallToCountReadsH() throws {
        let run = run(height: 4.5, exhale: 6)
        #expect(run.small, "it is detected, and left out as small")
        let verdict = try #require(run.verdict)
        #expect(verdict.symbol == .hold)
        #expect(Set(verdict.crossedOff) == ["Yes", "No"])
    }

    @Test func stillnessStillReadsH() throws {
        let run = run(height: 0, exhale: 6)
        #expect(!run.held && !run.small)
        #expect(try #require(run.verdict).symbol == .hold)
    }
}
