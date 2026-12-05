import Foundation
import Testing
@testable import BreathCore

@Suite struct DetectorTests {
    /// Flat heart rate with raised-cosine bumps (full width at half max = `fwhm`), on the detector's 10 Hz grid.
    private func run(bumps: [(center: Double, fwhm: Double, height: Double)], until end: Double,
                     sigma: Double? = 1) -> (events: [BreathEvent], detector: BreathEventDetector) {
        var config = BreathEventDetector.Config()
        config.fixedSigma = sigma
        var detector = BreathEventDetector(config: config)
        var events: [BreathEvent] = []
        var t = 0.0
        while t <= end {
            var bpm = 70.0
            for bump in bumps where abs(t - bump.center) < bump.fwhm {
                bpm += bump.height * (1 + cos(.pi * (t - bump.center) / bump.fwhm)) / 2
            }
            events += detector.push(time: t, bpm: bpm)
            t = (t * 10 + 1).rounded() / 10
        }
        return (events, detector)
    }

    @Test func measuresWidthWithinAThirdOfASecond() {
        let (events, _) = run(bumps: [(40, 3, 15), (70, 6, 15)], until: 100)
        #expect(events.count == 2)
        #expect(abs(events[0].width - 3) <= 0.3)
        #expect(abs(events[1].width - 6) <= 0.3)
    }

    @Test func ignoresBumpsUnderTheThreshold() {
        // Threshold is max(2.5σ, 4 bpm) = 4 bpm.
        let (events, _) = run(bumps: [(40, 3, 3), (70, 3, 12)], until: 100)
        #expect(events.count == 1)
        #expect(abs(events[0].peak - 12) < 1.5)
    }

    @Test func splitsTwoBreathsThatRunTogether() {
        let (events, _) = run(bumps: [(40, 3, 15), (44.5, 3, 15)], until: 80)
        #expect(events.count == 2)
    }

    @Test func climbFollowsTheRiseTime() {
        // A bump rises for exactly its fwhm, so the longer bump climbs for longer.
        let (events, _) = run(bumps: [(40, 2, 15), (70, 5, 15)], until: 100)
        #expect(events.count == 2)
        #expect(events[0].climb < 2.2)
        #expect(events[1].climb > 3.5)
    }

    @Test func settlingMeasuresTheRestingNoise() {
        var detector = BreathEventDetector()
        var t = 0.0
        while t < 40 {
            // A 2 bpm normal-breathing swing at 15 breaths a minute.
            _ = detector.push(time: t, bpm: 70 + 2 * sin(2 * .pi * 0.25 * t))
            t += 0.1
        }
        let sigma = detector.sigma ?? 0
        #expect(sigma > 1.2 && sigma < 2.6)
        #expect(detector.thresholdHigh == max(2.5 * sigma, 4))
        #expect(detector.settleProgress == 1)
    }

    @Test func aLastingRiseInHeartRateIsNotABreath() {
        // Heart rate steps from 70 to 85 bpm at 40 s and stays there (the patient sits up).
        var config = BreathEventDetector.Config()
        config.fixedSigma = 1
        var detector = BreathEventDetector(config: config)
        var events: [BreathEvent] = []
        var pendingLate = 0
        var t = 0.0
        while t <= 160 {
            events += detector.push(time: t, bpm: t < 40 ? 70 : 85)
            if t > 120, detector.isPending { pendingLate += 1 }
            t = (t * 10 + 1).rounded() / 10
        }
        #expect(events.isEmpty)
        #expect(pendingLate == 0)  // the baseline caught up
    }

    @Test func aPerfectlySteadyStartStillDetects() {
        var detector = BreathEventDetector()
        var events: [BreathEvent] = []
        var t = 0.0
        while t <= 80 {
            let bump = abs(t - 60) < 3 ? 15 * (1 + cos(.pi * (t - 60) / 3)) / 2 : 0
            events += detector.push(time: t, bpm: 70 + bump)
            t = (t * 10 + 1).rounded() / 10
        }
        #expect(detector.sigma == detector.config.minSigma)
        #expect(events.count == 1)
    }

    @Test func pipelineSkipsBreathsOnABadSignal() {
        var pipeline = BreathPipeline()
        #expect(pipeline.quality.level(at: 0) == .unknown)
        _ = pipeline.ingest(.snr(time: 0, db: 3))
        #expect(pipeline.quality.level(at: 0.5) == .bad)
        _ = pipeline.ingest(.bbi(time: 1, ms: 900))
        #expect(pipeline.quality.level(at: 1) == .bad)
        _ = pipeline.ingest(.snr(time: 2, db: 9))
        #expect(pipeline.quality.level(at: 2) == .good)
        #expect(pipeline.quality.level(at: 20) == .bad)  // no beat for 19 s
    }
}
