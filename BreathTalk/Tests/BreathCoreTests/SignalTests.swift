import Testing
@testable import BreathCore

@Suite struct SignalTests {
    @Test func lowPassGainAtTestFrequencies() {
        let filter = Biquad.lowPass(cutoff: 0.35, sampleRate: 10)
        #expect(abs(filter.gain(at: 0.02, sampleRate: 10) - 1) < 0.01)
        #expect(abs(filter.gain(at: 0.35, sampleRate: 10) - 0.7071) < 0.01)
        #expect(filter.gain(at: 2.0, sampleRate: 10) < 0.05)
    }

    @Test func highPassGainAtTestFrequencies() {
        let filter = Biquad.highPass(cutoff: 0.7, sampleRate: 12.5)
        #expect(filter.gain(at: 0.05, sampleRate: 12.5) < 0.01)
        #expect(abs(filter.gain(at: 0.7, sampleRate: 12.5) - 0.7071) < 0.01)
        #expect(abs(filter.gain(at: 3, sampleRate: 12.5) - 1) < 0.05)
        var primed = filter
        primed.prime(1000)
        for _ in 0..<5 { #expect(abs(primed.process(1000)) < 1e-6) }
    }

    @Test func lowPassPassesDCAfterPriming() {
        var filter = Biquad.lowPass(cutoff: 0.35, sampleRate: 10)
        filter.prime(5)
        for _ in 0..<5 { #expect(abs(filter.process(5) - 5) < 1e-9) }
    }

    @Test func runningMedianMatchesBruteForce() {
        var rng = SeededRandom(seed: 7)
        var running = RunningQuantile(capacity: 31)
        var window: [Double] = []
        for _ in 0..<500 {
            let x = rng.gaussian() * 10
            running.push(x)
            window.append(x)
            if window.count > 31 { window.removeFirst() }
            #expect(running.value == RobustStats.median(window))
        }
    }

    @Test func robustSigmaIgnoresOutliers() {
        var rng = SeededRandom(seed: 3)
        var xs = (0..<2000).map { _ in rng.gaussian() * 2 }
        xs += [500, -400, 900]
        let sigma = RobustStats.robustSigma(xs) ?? 0
        #expect(abs(sigma - 2) < 0.15)
    }

    @Test func cleanerSplitsAMissedBeat() {
        var cleaner = BBICleaner()
        var t = 0.0
        for _ in 0..<6 {
            t += 0.9
            #expect(cleaner.clean(time: t, ms: 900).count == 1)
        }
        t += 1.8
        let beats = cleaner.clean(time: t, ms: 1800)
        #expect(beats.count == 2)
        #expect(beats.map(\.ms) == [900, 900])
        #expect(abs(beats[0].time - (t - 0.9)) < 1e-9)
    }

    @Test func cleanerRejectsOutliersAndImplausibleValues() {
        var cleaner = BBICleaner()
        var t = 0.0
        for _ in 0..<6 {
            t += 0.9
            _ = cleaner.clean(time: t, ms: 900)
        }
        #expect(cleaner.clean(time: t + 0.4, ms: 400).isEmpty)  // premature beat
        #expect(cleaner.clean(time: t + 3, ms: 2600).isEmpty)  // too long, not a clean double
        #expect(cleaner.clean(time: t + 0.1, ms: 100).isEmpty)  // impossible
        #expect(cleaner.clean(time: t + 0.95, ms: 950).count == 1)
    }

    @Test func cleanerFollowsARealRhythmChange() {
        var cleaner = BBICleaner()
        var t = 0.0
        for _ in 0..<6 {
            t += 1.0
            _ = cleaner.clean(time: t, ms: 1000)
        }
        // Heart rate jumps from 60 to 100 bpm and stays: rejected at first, then the reference starts over.
        var accepted = 0
        for _ in 0..<12 {
            t += 0.6
            accepted += cleaner.clean(time: t, ms: 600).count
        }
        #expect(accepted >= 6)
    }

    @Test func resamplerInterpolatesOnTheGrid() {
        var resampler = BeatResampler(rate: 10)
        #expect(resampler.push(time: 1.0, ms: 1000).isEmpty)
        let points = resampler.push(time: 1.5, ms: 500)
        #expect(points.map(\.time) == [1.0, 1.1, 1.2, 1.3, 1.4, 1.5].map { $0 })
        #expect(abs(points.first!.bpm - 60) < 1e-9)
        #expect(abs(points.last!.bpm - 120) < 1e-9)
    }

    @Test func bandHREmulatorEmitsOncePerSecondRounded() {
        // A steady 75 bpm (800 ms) for 20 s.
        let beats = (1...25).map { SensorSample.bbi(time: Double($0) * 0.8, ms: 800) }
        let hr = BandHREmulator.perSecond(beats)
        let times = hr.map(\.time)
        #expect(times == (1...20).map(Double.init))
        for case .hr(_, let bpm) in hr { #expect(bpm == 75) }
        // A mix that averages to a fraction is rounded to a whole bpm.
        var emulator = BandHREmulator(smoothingSeconds: 2)
        _ = emulator.push(.bbi(time: 0.1, ms: 800))
        _ = emulator.push(.bbi(time: 0.8, ms: 700))
        let out = emulator.push(.bbi(time: 1.5, ms: 700))
        #expect(out == [.hr(time: 1, bpm: 80)])  // (75 + 85.7) / 2 = 80.4
    }

    @Test func heartRateCleanerRejectsOutliersAndStartsOver() {
        var cleaner = HRCleaner()
        for bpm in [70.0, 71, 69, 70, 72] { #expect(cleaner.clean(bpm: bpm) == bpm) }
        #expect(cleaner.clean(bpm: 250) == nil)  // implausible
        #expect(cleaner.clean(bpm: 140) == nil)  // a jump
        // The level really changed: after 4 rejections in a row the reference starts over.
        for _ in 0..<3 { #expect(cleaner.clean(bpm: 110) == nil) }
        #expect(cleaner.clean(bpm: 110) == 110)
        #expect(cleaner.acceptedCount == 6)
        #expect(cleaner.rejectedCount == 5)
    }

    @Test func resamplingHeartRateMatchesResamplingBeats() {
        var byBeat = BeatResampler()
        var byRate = BeatResampler()
        var t = 0.0
        for ms in [900.0, 880, 850, 870, 920, 950] {
            t += ms / 1000
            let a = byBeat.push(time: t, ms: ms)
            let b = byRate.push(time: t, bpm: 60_000 / ms)
            #expect(a.map(\.time) == b.map(\.time))
            #expect(zip(a, b).allSatisfy { abs($0.bpm - $1.bpm) < 1e-9 })
        }
    }
}
