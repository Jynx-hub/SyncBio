import Foundation
import Testing
@testable import BreathCore

/// Cross-off's big-breaths-only filter (`crossOffMinPeak`): on the band, a breath smaller than the minimum peak is left
/// out (so normal breathing reads as a hold), and a breath that passes it starts the game, short or long.
@Suite struct CrossOffMinPeakTests {
    private func engine(minPeak: Double?, select: SelectMode = .crossoff) -> BreathTalkEngine {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = select
        config.crossOffMinPeak = minPeak
        return BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
    }

    private func band(_ start: Double, peak: Double, length: Double = 2.5) -> SourceEvent {
        .breath(BreathEvent(start: start, end: start + length, width: length, rise: length / 2, climb: length / 2,
                            peak: peak, origin: .detected))
    }

    private func small(_ outputs: [EngineOutput]) -> Bool {
        outputs.contains { if case .signal(.smallBreath) = $0 { true } else { false } }
    }

    private func started(_ outputs: [EngineOutput]) -> Bool {
        outputs.contains { if case .game(.started) = $0 { true } else { false } }
    }

    @Test func defaultIsOffInTheEngineAndFiveSigmaOnTheBand() {
        #expect(BreathTalkEngine.Config().crossOffMinPeak == nil)
        #expect(CrossOffOptions.defaultMinPeak == 5.0)
    }

    @Test func aSmallBreathIsIgnoredAndDoesNotStartTheGame() {
        let engine = engine(minPeak: 6)
        let out = engine.handle(band(10, peak: 3.0))
        #expect(small(out))
        #expect(!started(out) && !engine.game.started)
        #expect(!out.contains { if case .game(.notStarted) = $0 { true } else { false } }, "left out before the game sees it")
        #expect(SignalNotice.smallBreath(peak: 3.0, min: 6).text.contains("small breath ignored"))
    }

    /// The start-gate bug: a big breath never started the game, because the start wanted a long breath at 3× the
    /// threshold, which a short (1-2 s) band breath of any size never met.
    @Test func aBigBreathStartsTheGameEvenWhenShort() {
        let engine = engine(minPeak: 6)
        let out = engine.handle(band(10, peak: 9.0, length: 1.2))
        #expect(started(out) && engine.game.started)
        #expect(!small(out))
    }

    @Test func aBigBreathAtExactlyTheMinimumPasses() {
        let engine = engine(minPeak: 6)
        #expect(started(engine.handle(band(10, peak: 6.0))))
    }

    @Test func onceStartedOnlyBigBreathsCountAsB() {
        let engine = engine(minPeak: 6)
        _ = engine.handle(band(10, peak: 12))
        #expect(engine.game.started)
        // Normal breathing through the beats: left out, nothing counts.
        for (i, t) in [14.0, 18.0, 22.0].enumerated() {
            let out = engine.handle(band(t, peak: 2.0 + Double(i)))
            #expect(small(out))
        }
        #expect(!(engine.game.beats?.input.contains(.breath) ?? false), "normal breathing reads as H, never B")
        // A deliberate breath is not ignored.
        let big = engine.handle(band(26, peak: 8))
        #expect(!small(big))
        #expect(big.contains { if case .symbol = $0 { true } else { false } })
    }

    @Test func withoutAMinimumEveryBreathCountsAsBefore() {
        let engine = engine(minPeak: nil)
        let out = engine.handle(band(10, peak: 3.0))
        #expect(!small(out))
        #expect(!engine.game.started, "the old start still wants a long, deep breath")
    }

    @Test func timedBreathsAndOtherModesIgnoreTheMinimum() {
        let timed = engine(minPeak: 6)
        let out = timed.handle(.breath(.direct(start: 10, end: 14.5)))
        #expect(!small(out) && started(out), "a held button is not measured in σ")
        let scan = engine(minPeak: 6, select: .scan)
        #expect(!small(scan.handle(band(10, peak: 2.0))), "filter is cross-off only")
        let code = engine(minPeak: 6, select: .code)
        #expect(!small(code.handle(band(10, peak: 2.0))))
    }

    @Test func phoneBandDetectionMatchesTheLiveFlagsAndLeavesTheDefaultConfigAlone() {
        var config = BreathTalkEngine.Config()
        CrossOffOptions.applyPhoneCrossOff(to: &config)
        #expect(config.signal == .fixed(.ppg))
        #expect(config.detector.maxThresholdBpm == 4)
        #expect(config.watch.weakCoverage == 0.3)
        #expect(config.watch.hold == false)
        #expect(config.gameTiming.beatSeconds == 7)
        #expect(config.perSecondHRGameTiming.beatSeconds == 7)
        #expect(config.crossOffMinPeak == 5)
        CrossOffOptions.applyPhoneCrossOff(to: &config, minPeak: 5)
        #expect(config.crossOffMinPeak == 5)
        #expect(CrossOffOptions.phoneMinPeaks == [5.0, 6.0, 7.0])

        // The Conversation tab and Morse keep the engine's ordinary defaults.
        let plain = BreathTalkEngine.Config()
        #expect(plain.signal == .auto)
        #expect(plain.crossOffMinPeak == nil)
        #expect(plain.watch.hold == true)
        #expect(plain.detector.maxThresholdBpm == 6)
        #expect(plain.watch.weakCoverage == 0.4)
        #expect(plain.gameTiming.beatSeconds == 6)
    }

    /// On 2026-12-06 a warm-up froze σ at 16 bpm (the other runs: 5–8). 6σ was then beyond any breath, every breath
    /// read as small, and nothing counted. The minimum peak is judged against σ held to `crossOffSigmaCap`.
    @Test func anInflatedWarmUpSigmaCannotPutTheMinimumOutOfReach() {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = .crossoff
        config.crossOffMinPeak = 6
        config.detector.fixedSigma = 16
        let noisy = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        // 3.2σ of 16 is as big as 6.4σ of the capped 8.
        #expect(started(noisy.handle(band(10, peak: 3.2))))
        let small = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        #expect(self.small(small.handle(band(10, peak: 2.0))), "2σ of 16 is 4σ of the capped 8: still small")
        // Under the cap, σ is used as it is.
        config.detector.fixedSigma = 6
        let calm = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        #expect(self.small(calm.handle(band(10, peak: 3.2))))
        #expect(calm.crossOffPeakScale == 1 && noisy.crossOffPeakScale == 2)
    }

    @Test func nothingIsReadingUntilTheFormingBreathIsBigEnough() {
        let engine = engine(minPeak: 6)
        _ = engine.handle(band(10, peak: 9))
        #expect(!engine.crossOffFormingIsBig, "nothing is forming")
        #expect(engine.crossOffReading == nil && engine.crossOffReadingBeat == nil)
        #expect(self.engine(minPeak: nil).crossOffFormingIsBig, "no minimum: every forming breath reads")
    }
}
