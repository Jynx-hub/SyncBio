import Foundation
import Testing
@testable import BreathCore

/// The start gate, the noisy-settle restart, the threshold cap and the weak-signal hold.
@Suite struct SignalWatchTests {
    /// Feeds the detector a noisy flat trace: a sine swing of `amplitude` bpm (σ of a sine is amplitude/√2), with optional
    /// gaps in the grid. Returns the detector once `until` is reached.
    private func settle(amplitude: (Double) -> Double, until end: Double, config: BreathEventDetector.Config = .init(),
                        skip: (Double) -> Bool = { _ in false }) -> BreathEventDetector {
        var detector = BreathEventDetector(config: config)
        var t = 0.0
        while t <= end {
            if !skip(t) { _ = detector.push(time: t, bpm: 70 + amplitude(t) * sin(2 * .pi * t / 4)) }
            t = (t * 10 + 1).rounded() / 10
        }
        return detector
    }

    @Test func capsTheThresholdButNotTheDeepBreathOne() {
        var config = BreathEventDetector.Config()
        config.fixedSigma = 4
        let detector = BreathEventDetector(config: config)
        #expect(detector.thresholdHigh == 6)
        #expect(detector.uncappedThresholdHigh == 10)
        config.maxThresholdBpm = nil
        #expect(BreathEventDetector(config: config).thresholdHigh == 10)
        // A calm start still sits on the floor.
        config.fixedSigma = 1
        config.maxThresholdBpm = 6
        #expect(BreathEventDetector(config: config).thresholdHigh == 4)
    }

    @Test func aNoisySettleRunsAgainThenStands() {
        // σ ≈ 7 bpm all along: settles end at 30 s and 50 s and are run again, the third (at 70 s) is kept.
        let detector = settle(amplitude: { _ in 10 }, until: 69)
        #expect(detector.settleRestarts == 2)
        #expect(detector.lastRejectedSigma.map { $0 > 4.5 } == true)
        #expect(detector.sigma == nil)
        let done = settle(amplitude: { _ in 10 }, until: 71)
        #expect(done.sigma.map { $0 > 4.5 } == true)
        #expect(done.thresholdHigh == 6)
    }

    @Test func aNoisyStartThatCalmsDownGetsTheCalmSigma() {
        // Noisy for the first settle, calm after: the restart measures the calm part.
        let detector = settle(amplitude: { $0 < 31 ? 10 : 1 }, until: 60)
        #expect(detector.settleRestarts == 1)
        #expect(detector.sigma.map { $0 < 1.5 } == true)
    }

    @Test func noRestartWhenTheSettleIsCalm() {
        let detector = settle(amplitude: { _ in 1 }, until: 31)
        #expect(detector.settleRestarts == 0)
        #expect(detector.sigma != nil)
    }

    @Test func aGapInTheSettleIsLeftOut() {
        // A 6 s hole in the grid, and a 30 bpm jump right after it that the filter swings on.
        var config = BreathEventDetector.Config()
        config.maxSettleSigma = nil
        let jump: (Double) -> Bool = { $0 > 15 && $0 < 21 }
        var detector = BreathEventDetector(config: config)
        var t = 0.0
        while t <= 31 {
            if !jump(t) {
                let bpm = 70 + sin(2 * .pi * t / 4) + (t >= 21 && t < 22 ? 30 : 0)
                _ = detector.push(time: t, bpm: bpm)
            }
            t = (t * 10 + 1).rounded() / 10
        }
        #expect(detector.settleGapPauses == 1)
        // The sine alone has σ ≈ 0.7 after filtering; the jump would have pushed it well past that.
        #expect(detector.sigma.map { $0 < 1.5 } == true)
    }

    @Test func restartSettleDoesNothingOnceSettled() {
        var detector = settle(amplitude: { _ in 1 }, until: 31)
        let sigma = detector.sigma
        detector.restartSettle(at: 31)
        #expect(detector.sigma == sigma)
        #expect(detector.settleProgress == 1)
    }

    // MARK: The watch

    private func beats(_ coverage: inout BeatCoverage, from start: Double, to end: Double, every step: Double = 1) {
        var t = start
        while t <= end {
            coverage.record(time: t, covering: 1)
            t += step
        }
    }

    @Test func cleanBeatsNeverCloseTheGate() {
        var watch = SignalWatch()
        var coverage = BeatCoverage()
        var notices: [SignalNotice] = []
        for t in stride(from: 1.0, through: 60, by: 1) {
            coverage.record(time: t, covering: 1)
            let (action, said) = watch.observe(now: t, coverage: coverage, settled: t > 30)
            #expect(action == .none)
            notices += said
        }
        #expect(notices.isEmpty)
    }

    @Test func gateWaitsForTenSteadySecondsThenOpens() {
        var watch = SignalWatch()
        var coverage = BeatCoverage()
        // Every other second for 15 s: 50% coverage.
        beats(&coverage, from: 1, to: 15, every: 2)
        var (action, said) = watch.observe(now: 15, coverage: coverage, settled: false)
        #expect(watch.isWaitingForSteadyBeats)
        #expect(action == .restartSettle(at: 15))
        #expect(said.count == 1)
        // Steady from 16 s: the gate opens once the trailing 10 s (ending 1.5 s back) is covered enough.
        var opened: Double?
        for t in stride(from: 16.0, through: 29, by: 1) {
            coverage.record(time: t, covering: 1)
            (action, said) = watch.observe(now: t, coverage: coverage, settled: false)
            if said.contains(where: { if case .steadyBeats = $0 { true } else { false } }) {
                opened = t
                // The steady window stands in for the settle's skip.
                #expect(action == .restartSettle(at: t - 1.5 - 10))
            }
        }
        #expect(opened.map { $0 >= 18 && $0 <= 26 } == true)
        #expect(!watch.isWaitingForSteadyBeats)
    }

    @Test func gateStopsWaitingAfterThirtySeconds() {
        var watch = SignalWatch()
        var coverage = BeatCoverage()
        var notices: [SignalNotice] = []
        for t in stride(from: 1.0, through: 45, by: 2) {
            coverage.record(time: t, covering: 1)
            notices += watch.observe(now: t, coverage: coverage, settled: false).1
        }
        #expect(notices.contains(where: { if case .gaveUpWaiting = $0 { true } else { false } }))
        #expect(!watch.isWaitingForSteadyBeats)
        #expect(watch.observe(now: 47, coverage: coverage, settled: false).0 == .none)
    }

    @Test func holdsOnPatchyBeatsAndOnAGapThenRecovers() {
        var watch = SignalWatch()
        var coverage = BeatCoverage()
        beats(&coverage, from: 1, to: 40)
        #expect(watch.observe(now: 40, coverage: coverage, settled: true).1.isEmpty)
        // The band stops: a gap over 10 s holds, by ticks alone.
        var said = watch.observe(now: 51, coverage: coverage, settled: true).1
        #expect(watch.isHolding)
        #expect(said.count == 1)
        #expect(watch.observe(now: 52, coverage: coverage, settled: true).1.isEmpty)
        // A breath read on that is dropped; one timed directly isn't.
        var weak = BreathEvent(start: 49, end: 52, width: 3, rise: 1, climb: 1, peak: 6, origin: .detected)
        weak.confidence = 0.2
        #expect(watch.holds(weak))
        #expect(!watch.holds(.direct(start: 50, end: 52)))
        // Beats back: 10 s steady and the 20 s window past weak + 0.1 recovers.
        beats(&coverage, from: 53, to: 70)
        said = []
        for t in stride(from: 53.0, through: 70, by: 1) { said += watch.observe(now: t, coverage: coverage, settled: true).1 }
        #expect(!watch.isHolding)
        #expect(said.count == 1)
        // A breath that began during the hold is still dropped, unless its own beats were clean.
        #expect(watch.holds(weak))
        weak.confidence = 0.8
        #expect(!watch.holds(weak))
    }

    @Test func patchyCoverageHolds() {
        var watch = SignalWatch()
        var coverage = BeatCoverage()
        beats(&coverage, from: 1, to: 30)
        _ = watch.observe(now: 30, coverage: coverage, settled: true)
        // One beat in four for 20 s: 25% coverage, no gap over 10 s.
        beats(&coverage, from: 34, to: 54, every: 4)
        for t in stride(from: 31.0, through: 54, by: 1) { _ = watch.observe(now: t, coverage: coverage, settled: true) }
        #expect(watch.isHolding)
    }

    @Test func noHoldWhenTurnedOff() {
        var config = SignalWatch.Config()
        config.hold = false
        var watch = SignalWatch(config: config)
        var coverage = BeatCoverage()
        beats(&coverage, from: 1, to: 30)
        _ = watch.observe(now: 50, coverage: coverage, settled: true)
        #expect(!watch.isHolding)
    }

    @Test func pipelineReportsTheGateAndFixedSigmaSkipsIt() {
        var pipeline = BreathPipeline()
        // A beat every 1.5 s, each covering 0.6 s: coverage 40%.
        for i in 0..<20 { _ = pipeline.ingest(.bbi(time: 1 + Double(i) * 1.5, ms: 600)) }
        let notices = pipeline.takeNotices()
        #expect(notices.contains(where: { if case .waitingForSteadyBeats = $0 { true } else { false } }))
        #expect(pipeline.watch.isWaitingForSteadyBeats)

        var config = BreathEventDetector.Config()
        config.fixedSigma = 1
        var fixed = BreathPipeline(detector: config)
        for i in 0..<20 { _ = fixed.ingest(.bbi(time: 1 + Double(i) * 1.5, ms: 600)) }
        #expect(!fixed.watch.isWaitingForSteadyBeats)
    }

    @Test func simIsUntouchedByTheChecks() throws {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var notices: [SignalNotice] = []
        var spoken: [String] = []
        for event in try ScriptedSource(script: "HI", physiology: .init(), seed: 1).allEvents() {
            for output in engine.handle(event) {
                if case .signal(let notice) = output { notices.append(notice) }
                if case .effect(.speak(let text)) = output { spoken.append(text) }
            }
        }
        #expect(notices.isEmpty)
        #expect(spoken == ["hi"])
    }

    @Test func noticeLinesKeepTheMetricFormatsClear() {
        // None of these may look like the lines the replay metric counts ("breath →", "letter ", "noise level set").
        let lines = [SignalNotice.waitingForSteadyBeats(coverage: 0.45), .steadyBeats(coverage: 0.9), .gaveUpWaiting(seconds: 30),
                     .settleGap(seconds: 6), .noisyRestart(sigma: 5.4, limit: 4.5, attempt: 1, of: 2),
                     .noisyAccepted(sigma: 5.6, threshold: 6), .weak(coverage: 0.38, gap: 12), .recovered(coverage: 0.78),
                     .heldBreath].map(\.text)
        #expect(lines[0] == "adjust the band: waiting for steady beats (coverage 45% over 10 s)")
        #expect(lines[6] == "weak signal, adjust the band (beat coverage 38% over 20 s, gap 12 s)")
        for line in lines {
            #expect(!line.hasPrefix("breath →") && !line.hasPrefix("letter ") && !line.contains("noise level set"))
        }
    }
    @Test func acceptBestSigmaAdoptsANoisySettleInsteadOfWaitingThroughRestarts() {
        // The same noisy start that used to sit without a σ until ~70 s (two restarts, then a third settle).
        var detector = settle(amplitude: { _ in 10 }, until: 30)
        #expect(detector.sigma == nil, "the first settle was thrown away as noisy")
        #expect(detector.lastRejectedSigma != nil)
        let accepted = detector.acceptBestSigma()
        #expect(accepted, "the rejected σ is enough to proceed at the 30 s cap")
        #expect(detector.sigma != nil)
        let again = detector.acceptBestSigma()
        #expect(again, "already settled stays settled")
    }

    @Test func acceptBestSigmaHasNothingToAdoptOnAFreshDetector() {
        var detector = BreathEventDetector()
        let accepted = detector.acceptBestSigma()
        #expect(!accepted)
        #expect(detector.sigma == nil)
    }

    @Test func prepareShortCalibrationSettleShortensAFreshStartAndLeavesAWarmOne() {
        var fresh = BreathPipeline()
        fresh.prepareShortCalibrationSettle(seconds: 20)
        #expect(fresh.detector.config.settleSeconds == 20)
        #expect(fresh.watch.config.startGate == false)

        var config = BreathEventDetector.Config()
        config.fixedSigma = 1.5
        var warm = BreathPipeline(detector: config)
        let before = warm.detector.config.settleSeconds
        warm.prepareShortCalibrationSettle(seconds: 20)
        #expect(warm.detector.sigma == 1.5)
        #expect(warm.detector.config.settleSeconds == before)
        #expect(warm.watch.config.startGate, "a warm pipeline is left as it is")
    }

    @Test func aShortQuietStartFinishesInAbout20s() {
        var config = BreathEventDetector.Config()
        config.settleSeconds = 20
        let detector = settle(amplitude: { _ in 1 }, until: 21, config: config)
        #expect(detector.sigma != nil)
        #expect(detector.settleRestarts == 0)
    }
}
