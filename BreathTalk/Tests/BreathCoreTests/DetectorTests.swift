import Foundation
import Testing
@testable import BreathCore

@Suite struct DetectorTests {
    /// Flat heart rate with raised-cosine bumps (full width at half max = `fwhm`), on the detector's 10 Hz grid.
    private func run(bumps: [(center: Double, fwhm: Double, height: Double)], until end: Double, sigma: Double? = 1,
                     atPeak: Bool = false, early: Bool = false, extra: (Double) -> Double = { _ in 0 },
                     onEvent: (BreathEventDetector) -> Void = { _ in }) -> (events: [BreathEvent], detector: BreathEventDetector) {
        var config = BreathEventDetector.Config()
        config.fixedSigma = sigma
        config.reportAtPeak = atPeak
        var detector = BreathEventDetector(config: config)
        detector.earlyConfirm = early
        var events: [BreathEvent] = []
        var t = 0.0
        while t <= end {
            var bpm = 70.0 + extra(t)
            for bump in bumps where abs(t - bump.center) < bump.fwhm {
                bpm += bump.height * (1 + cos(.pi * (t - bump.center) / bump.fwhm)) / 2
            }
            let found = detector.push(time: t, bpm: bpm)
            events += found
            if !found.isEmpty { onEvent(detector) }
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

    @Test func reportsABreathAtItsPeak() {
        let bumps: [(center: Double, fwhm: Double, height: Double)] = [(40, 3, 15), (70, 6, 15)]
        let late = run(bumps: bumps, until: 100).events
        var relaxing: [(pending: Bool, relaxing: Bool, since: Double?)] = []
        let early = run(bumps: bumps, until: 100, atPeak: true) { relaxing.append(($0.isPending, $0.isRelaxing, $0.pendingSince)) }.events
        #expect(early.count == 2 && late.count == 2)
        for (e, l) in zip(early, late) {
            #expect(e.end < l.end - 0.5, "counted at the peak, not once the trace is back down")
            #expect(e.start == l.start)
            #expect(abs(e.rise - l.rise) < 0.1)
            #expect(abs(e.climb - l.climb) < 0.1)
            #expect(abs(e.peak - l.peak) < 0.1)
        }
        // Still pending, so gap timers wait for the tail, but nothing new is forming.
        #expect(relaxing.allSatisfy { $0.pending && $0.relaxing && $0.since == nil })
    }

    @Test func aBreathAtItsPeakCountsOnce() {
        // A second, smaller hump on the way down: the dip is too shallow for a second breath.
        let (events, detector) = run(bumps: [(40, 3, 15), (43, 1.5, 3)], until: 80, atPeak: true)
        #expect(events.count == 1)
        #expect(!detector.isPending)
        // A plateau with a wobble on top is one breath too.
        let wobble = run(bumps: [(40, 6, 15)], until: 80, atPeak: true, extra: { t in abs(t - 41) < 1 ? -4 * cos(.pi * (t - 41) / 2) : 0 })
        #expect(wobble.events.count == 1)
    }

    @Test func twoBreathsThatRunTogetherCountAtTheirPeaks() {
        let late = run(bumps: [(40, 3, 15), (44.5, 3, 15)], until: 80).events
        let (early, _) = run(bumps: [(40, 3, 15), (44.5, 3, 15)], until: 80, atPeak: true)
        #expect(early.count == 2 && late.count == 2)
        #expect(early[1].end < late[1].end - 0.5)
        #expect(early[1].start > early[0].end, "the second breath starts at the dip between them")
    }

    @Test(arguments: [
        // A normal breath's bump that clears the threshold, then a deep breath rising out of its shallow dip.
        [(40.0, 1.0, 6.0), (43.0, 2.5, 15.0)],
        [(40.0, 1.5, 6.0), (43.5, 3.0, 15.0)],
        [(40.0, 1.0, 8.0), (44.0, 4.0, 15.0)],
    ])
    func aBumpJustBeforeADeepBreathDoesntStandInForIt(bumps: [(Double, Double, Double)]) {
        let bumps = bumps.map { (center: $0.0, fwhm: $0.1, height: $0.2) }
        let late = run(bumps: bumps, until: 90).events
        let early = run(bumps: bumps, until: 90, atPeak: true).events
        #expect(early.count == late.count)
        for (e, l) in zip(early, late) {
            #expect(abs(e.peak - l.peak) < 0.1)
            #expect(abs(e.climb - l.climb) < 0.1)
        }
    }

    @Test(arguments: [false, true])
    func sittingUpIsNotABreath(atPeak: Bool) {
        // Heart rate jumps ~20 bpm, then settles 10 bpm up (an overshoot on sitting up): it falls past half its peak,
        // but too slowly to be a breath, and it never comes back down.
        let (events, _) = run(bumps: [], until: 160, atPeak: atPeak, extra: { t in
            t < 40 ? 0 : (10 + 10 * exp(-(t - 40) / 6)) * min(1, (t - 40) / 3)
        })
        #expect(events.isEmpty)
    }

    @Test(arguments: [false, true])
    func aLastingRiseInHeartRateIsNotABreath(atPeak: Bool) {
        // Heart rate steps from 70 to 85 bpm at 40 s and stays there (the patient sits up).
        var config = BreathEventDetector.Config()
        config.fixedSigma = 1
        config.reportAtPeak = atPeak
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

    // Early confirmation (scan picks): the same breaths, reported sooner.

    @Test func earlyConfirmReportsTheSameBreathsSooner() {
        // A short breath, a typical band breath, and a slower one.
        let bumps: [(center: Double, fwhm: Double, height: Double)] = [(40, 3, 15), (70, 4, 15), (100, 6, 15)]
        let usual = run(bumps: bumps, until: 130, atPeak: true).events
        let early = run(bumps: bumps, until: 130, atPeak: true, early: true).events
        #expect(early.count == 3 && usual.count == 3)
        for (e, u) in zip(early, usual) {
            #expect(e.start == u.start, "the same start, so scan looks up the same word")
            #expect(e.end <= u.end)
        }
        // Reported this soon after the peak (the bump's center): 1.5 s, 1.7 s and 2.2 s, against 2.1 s, 2.5 s and 3.3 s
        // waiting for the trace to fall to 0.6 of it. The slow one confirms early only with the 1.5 s window.
        #expect(early[0].end <= usual[0].end - 0.4)
        #expect(early[1].end <= usual[1].end - 0.4)
        #expect(early[2].end <= usual[2].end - 0.8)
        #expect(early[0].end - 40 <= 1.7)
        #expect(early[1].end - 70 <= 1.9)
        #expect(early[2].end - 100 <= 2.4)
    }

    @Test(arguments: [
        [(40.0, 1.0, 6.0), (43.0, 2.5, 15.0)],
        [(40.0, 1.5, 6.0), (43.5, 3.0, 15.0)],
        [(40.0, 1.0, 8.0), (44.0, 4.0, 15.0)],
    ])
    func earlyConfirmCountsABumpBeforeADeepBreathOnce(bumps: [(Double, Double, Double)]) {
        let bumps = bumps.map { (center: $0.0, fwhm: $0.1, height: $0.2) }
        let usual = run(bumps: bumps, until: 90, atPeak: true).events
        let early = run(bumps: bumps, until: 90, atPeak: true, early: true).events
        #expect(early.count == usual.count)
        #expect(early.map(\.start) == usual.map(\.start))
    }

    @Test func earlyConfirmStillCountsAHumpOnTheWayDownOnce() {
        #expect(run(bumps: [(40, 3, 15), (43, 1.5, 3)], until: 80, atPeak: true, early: true).events.count == 1)
        let wobble = run(bumps: [(40, 6, 15)], until: 80, atPeak: true, early: true,
                         extra: { t in abs(t - 41) < 1 ? -4 * cos(.pi * (t - 41) / 2) : 0 })
        #expect(wobble.events.count == 1)
    }

    @Test func earlyConfirmLeavesSittingUpAndALastingRiseOut() {
        // The overshoot of `sittingUpIsNotABreath` falls too slowly to confirm within the window.
        let sittingUp = run(bumps: [], until: 160, atPeak: true, early: true, extra: { t in
            t < 40 ? 0 : (10 + 10 * exp(-(t - 40) / 6)) * min(1, (t - 40) / 3)
        })
        #expect(sittingUp.events.isEmpty)
        // A step that stays up never falls at all.
        let step = run(bumps: [], until: 160, atPeak: true, early: true, extra: { t in t < 40 ? 0 : 15 })
        #expect(step.events.isEmpty)
        #expect(!step.detector.isPending)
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
