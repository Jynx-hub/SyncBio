import Foundation
import Testing
@testable import BreathCore

/// Per-user big-breath calibration: the threshold maths, the measuring engine, and the session's phases.
@Suite struct BigBreathCalibrationTests {
    private typealias Calibration = BigBreathCalibration

    private func compute(normal: [Double], rises: [Double] = [], big: [Double]) -> Calibration.Result {
        Calibration.compute(normalPeaks: normal, normalRises: rises, bigPeaks: big)
    }

    // MARK: compute

    @Test func goodSeparationPicksALevelBiasedTowardNormalBreaths() {
        let result = compute(normal: [2, 3, 2.5], big: [9, 10, 11])
        #expect(result.calibrated)
        #expect(result.normalLevel == 2.5)
        #expect(result.bigLevel == 10)
        #expect(abs(result.minPeak - 4.75) < 1e-9, "0.7 × 2.5 + 0.3 × 10")
        #expect(result.suggested == result.minPeak)
        #expect(result.normalLevel < result.minPeak && result.minPeak <= result.bigLevel!)
    }

    @Test func modestSeparationLikeARealRunCalibrates() {
        // A real run: normal 3σ, big 4.2σ (1.4×) used to fail the 1.6× gate and keep 6σ, above this person's big breaths.
        let result = compute(normal: [3], big: [4.2, 4.2])
        #expect(result.calibrated)
        #expect(result.failure == nil)
        #expect(abs(result.minPeak - 3.36) < 1e-9, "0.7 × 3 + 0.3 × 4.2")
    }

    @Test func separationAtTheGateCalibrates() {
        let result = compute(normal: [4], big: [5, 5])
        #expect(result.calibrated, "5 is exactly 1.25 × 4")
        #expect(abs(result.minPeak - 4.3) < 1e-9)
    }

    @Test func poorSeparationStillSuggestsALevelBetweenThem() {
        let result = compute(normal: [4], big: [4.8, 4.8])
        #expect(!result.calibrated)
        #expect(result.failure == .poorSeparation(normal: 4, big: 4.8))
        let suggested = try! #require(result.suggested)
        #expect(4 < suggested && suggested <= 4.8)
        #expect(abs(suggested - 4.24) < 1e-9)
        #expect(result.minPeak == suggested, "not \(CrossOffOptions.defaultMinPeak)σ")
        let text = result.failure!.text
        #expect(text.contains("4.0σ") && text.contains("4.8σ"))
        #expect(text.contains("deeper and longer"))
        let accepted = try! #require(result.acceptingSuggestion())
        #expect(accepted.calibrated && accepted.minPeak == suggested)
    }

    @Test func bigNoBiggerThanNormalKeepsTheDefault() {
        let result = compute(normal: [4], big: [3.5, 3.5])
        #expect(result.failure == .poorSeparation(normal: 4, big: 3.5))
        #expect(result.suggested == nil)
        #expect(result.acceptingSuggestion() == nil)
        #expect(result.minPeak == CrossOffOptions.defaultMinPeak)
    }

    @Test func thresholdIsClampedToTheRange() {
        let low = compute(normal: [2], big: [2.5, 2.5])
        #expect(low.calibrated && low.minPeak == 2.5, "0.7 × 2 + 0.3 × 2.5 = 2.15, clamped up")
        let high = compute(normal: [9], big: [16, 16])
        #expect(high.calibrated && high.minPeak == 10)
    }

    /// A rested calibration with very big breaths mustn't lift the bar past the default: in-use breaths peak lower.
    @Test func theLevelIsCappedAtTheDefaultUnlessNormalBreathsAreNearIt() {
        let big = compute(normal: [4], big: [16, 16])
        #expect(big.calibrated && big.minPeak == CrossOffOptions.defaultMinPeak, "0.7 × 4 + 0.3 × 16 = 7.6, capped")
        let loud = compute(normal: [4.5], big: [16, 16])
        #expect(loud.calibrated && abs(loud.minPeak - 5.625) < 1e-9, "the cap moves to 1.25 × normal")
    }

    @Test func aClampedThresholdOutsideTheLevelsFails() {
        let result = compute(normal: [10.5], big: [17, 17])
        #expect(result.failure == .outsideRange(threshold: 10))
        #expect(result.suggested == nil)
        #expect(result.minPeak == CrossOffOptions.defaultMinPeak)
    }

    @Test func oneBigBreathIsTooFew() {
        let result = compute(normal: [2], big: [10])
        #expect(result.failure == .tooFewBigBreaths(found: 1))
        #expect(result.minPeak == CrossOffOptions.defaultMinPeak)
        #expect(result.failure!.text.contains("1 big breath "))
        #expect(result.suggested == nil)
        #expect(compute(normal: [2], big: []).failure == .tooFewBigBreaths(found: 0))
    }

    @Test func noNormalDetectionsFallsBackToTheFloor() {
        let result = compute(normal: [], big: [8, 8, 8])
        #expect(result.normalLevel == Calibration.normalFloor)
        #expect(result.calibrated)
        #expect(abs(result.minPeak - 3.8) < 1e-9, "0.7 × 2 + 0.3 × 8")
        #expect(compute(normal: [1], rises: [0.5, 1.2], big: [8, 8]).normalLevel == Calibration.normalFloor)
    }

    @Test func normalLevelIsTheMedianOverPeaksAndRisesSoOneFidgetCantMoveIt() {
        let result = compute(normal: [3], rises: [2.5, 3.5, 9], big: [12, 12])
        #expect(result.normalLevel == 3.25)
    }

    // MARK: measuring engine

    private func calibrationEngine() -> BreathTalkEngine {
        var config = BreathTalkEngine.Config()
        CrossOffOptions.applyCalibration(to: &config)
        return BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
    }

    private func band(_ start: Double, peak: Double, length: Double = 2.5) -> SourceEvent {
        .breath(BreathEvent(start: start, end: start + length, width: length, rise: length / 2, climb: length / 2,
                            peak: peak, origin: .detected))
    }

    @Test func applyCalibrationMeasuresCrossOffWithNoUndo() {
        var config = BreathTalkEngine.Config()
        CrossOffOptions.applyCalibration(to: &config)
        #expect(config.mode == .game)
        #expect(config.game.select == .crossoff)
        #expect(config.crossOffMinPeak == Calibration.measuringMinPeak)
        #expect(config.undo == nil)
    }

    @Test func aBigBreathIsReportedWithItsPeakAndTheGameNeverStarts() {
        let engine = calibrationEngine()
        let out = engine.handle(band(10, peak: 14, length: 6))
        #expect(out.contains(.signal(.smallBreath(peak: 14, min: Calibration.measuringMinPeak))))
        #expect(!out.contains { if case .game(.started) = $0 { true } else { false } })
        #expect(!engine.game.started)
        #expect(engine.crossOffFormingPeak == nil, "no candidate forming")
    }

    // MARK: session

    private func small(_ peak: Double) -> [EngineOutput] {
        [.signal(.smallBreath(peak: peak, min: Calibration.measuringMinPeak))]
    }

    @Test func sessionTimerFollowsTheSessionClock() {
        var session = BigBreathCalibrationSession()
        session.update(now: 5, settling: true, outputs: [], formingPeak: nil)
        #expect(session.settleElapsed == 0)
        #expect(session.progress == 0)
        session.update(now: 17, settling: true, outputs: [], formingPeak: nil)
        #expect(session.settleElapsed == 12)
        #expect(session.progress == 0, "settle has no fixed length, so progress stays at 0")
        session.update(now: 20, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .normal(remaining: 20))
        #expect(session.progress == 0)
        session.update(now: 30, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .normal(remaining: 10))
        #expect(session.progress == 10 / session.measuringDuration)
        session.update(now: 40, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .big(index: 0, remaining: 8))
        #expect(session.progress == 20 / session.measuringDuration)
        session.update(now: 44, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .big(index: 0, remaining: 4))
        #expect(session.progress == 24 / session.measuringDuration)
        session.update(now: 48, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .rest(next: 1, remaining: 4))
        #expect(session.progress == 28 / session.measuringDuration)
        session.update(now: 50, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .rest(next: 1, remaining: 2))
        #expect(session.progress == 30 / session.measuringDuration)
    }

    @Test func sessionRunsEveryPhaseAndCountsALatePeakInsideTheGrace() {
        var session = BigBreathCalibrationSession()
        session.update(now: 0, settling: true, outputs: small(30), formingPeak: nil)
        #expect(session.phase == .settling, "nothing counts while settling")

        // Normal: 20 s from t = 1.
        session.update(now: 1, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .normal(remaining: 20))
        session.update(now: 3, settling: false, outputs: [], formingPeak: 1.5)
        session.update(now: 4, settling: false, outputs: [], formingPeak: 2.4)
        session.update(now: 5, settling: false, outputs: [], formingPeak: nil)   // episode rise 2.4
        session.update(now: 8, settling: false, outputs: small(3.0), formingPeak: nil)
        session.update(now: 12, settling: false, outputs: [], formingPeak: 2.6)  // still forming at the end: 2.6
        #expect(session.phase == .normal(remaining: 9))
        session.update(now: 21, settling: false, outputs: [], formingPeak: 2.6)
        #expect(session.phase == .big(index: 0, remaining: 8))

        // Big 0 (21–29): two breaths, the largest kept.
        session.update(now: 24, settling: false, outputs: small(9), formingPeak: nil)
        session.update(now: 27, settling: false, outputs: small(11), formingPeak: nil)
        session.update(now: 29, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .rest(next: 1, remaining: 4))
        #expect(session.bigPeaksSoFar == [11])

        // Rest: the heart answers a big breath seconds late, so a peak reported here is the breath just taken.
        session.update(now: 31, settling: false, outputs: small(12), formingPeak: nil)
        #expect(session.phase == .rest(next: 1, remaining: 2))
        #expect(session.bigPeaksSoFar == [12])
        session.update(now: 33, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .big(index: 1, remaining: 8))

        // Big 1 (33–41): the breath is still forming at 41, its peak reports inside the grace.
        session.update(now: 38, settling: false, outputs: [], formingPeak: 5)
        session.update(now: 41, settling: false, outputs: [], formingPeak: 8)
        #expect(session.phase == .big(index: 1, remaining: 0), "kept open for the forming breath")
        session.update(now: 43, settling: false, outputs: small(10), formingPeak: nil)
        #expect(session.phase == .rest(next: 2, remaining: 4))
        #expect(session.bigPeaksSoFar == [12, 10])

        // Big 2 (47–55): nothing detected in the window, and a breath still forming past the grace closes it.
        session.update(now: 47, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .big(index: 2, remaining: 8))
        session.update(now: 56, settling: false, outputs: [], formingPeak: 4)
        session.update(now: 59, settling: false, outputs: [], formingPeak: 4)
        #expect(session.bigPeaksSoFar == [12, 10, nil])
        // The last big breath gets a rest too, where its late peak still counts.
        #expect(session.phase == .rest(next: 3, remaining: 4))
        session.update(now: 61, settling: false, outputs: small(9), formingPeak: nil)
        #expect(session.bigPeaksSoFar == [12, 10, 9])
        session.update(now: 63, settling: false, outputs: [], formingPeak: nil)

        // normal = median(3.0, 2.4, 2.6) = 2.6, big = median(12, 10, 9) = 10.
        let expected = BigBreathCalibration.compute(normalPeaks: [3.0], normalRises: [2.4, 2.6], bigPeaks: [12, 10, 9])
        #expect(session.phase == .done(expected))
        #expect(expected.calibrated)
        #expect(expected.normalLevel == 2.6 && expected.bigLevel == 10)
        #expect(session.progress == 1)

        // Done stays done.
        session.update(now: 70, settling: false, outputs: small(50), formingPeak: nil)
        #expect(session.phase == .done(expected))
    }

    @Test func settleTimesOutInsteadOfHanging() {
        var session = BigBreathCalibrationSession()
        session.update(now: 0, settling: true, outputs: [], formingPeak: nil)
        #expect(session.phase == .settling)
        session.update(now: 29, settling: true, outputs: [], formingPeak: nil)
        #expect(session.phase == .settling)
        #expect(session.settleElapsed == 29)
        session.update(now: 30, settling: true, outputs: [], formingPeak: nil)
        guard case .done(let result) = session.phase else {
            Issue.record("session still settling after the 30 s cap")
            return
        }
        #expect(result.failure == .unsettled)
        #expect(result.minPeak == CrossOffOptions.defaultMinPeak)
        #expect(result.failure?.text.contains("too noisy") == true)
    }

    @Test func aWarmBaselineStartsMeasuringAtOnce() {
        var session = BigBreathCalibrationSession()
        session.update(now: 5, settling: false, outputs: [], formingPeak: nil)
        #expect(session.phase == .normal(remaining: 20))
        #expect(session.progress == 0)
    }
}
