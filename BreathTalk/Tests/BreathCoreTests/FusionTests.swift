import Foundation
import Testing
@testable import BreathCore

/// The fused breath signal (`RespiratoryFusion`) and its parts.
@Suite struct FusionTests {
    /// Steady beats as `bbi` samples.
    private func beats(bpm: Double, seconds: Double, seed: UInt64 = 1) -> [SensorSample] {
        var rng = SeededRandom(seed: seed)
        var out: [SensorSample] = []
        var t = 0.0, last = 0.0
        while t < seconds {
            t += 60 / bpm + 0.01 * rng.gaussian()
            out.append(.bbi(time: t, ms: (t - last) * 1000))
            last = t
        }
        return out
    }

    @Test func ppgBaselineTrackerMatchesTheOfflineBaseline() {
        // A gap at 30–33 s restarts both.
        let ppg = SyntheticPPG.samples(beats(bpm: 70, seconds: 60)).filter { !(30..<33).contains($0.time) }
        var tracker = PPGBaselineTracker()
        var live: [(time: Double, value: Double)] = []
        for case .ppg(let t, let v) in ppg { live += tracker.push(time: t, value: v) }
        let offline = BreathSignals.baseline(ppg)
        #expect(live.count == offline.count)
        #expect(live.count > 500)
        #expect(zip(live, offline).allSatisfy { $0.time == $1.time && $0.value == $1.value })
    }

    /// A 10 Hz grid from `from` to `to` (seconds).
    private func grid(_ from: Double, _ to: Double) -> [Double] {
        Array(Int(from * 10)..<Int(to * 10)).map { Double($0) / 10 }
    }

    /// Heart rate swinging with a 6 s breath, plus noise.
    private func heartRate(_ t: Double, _ rng: inout SeededRandom) -> Double {
        66 + 4 * sin(2 * .pi * t / 6) + 0.3 * rng.gaussian()
    }

    @Test func fusionWithOnlyHeartRatePassesItThroughExactly() {
        var fusion = RespiratoryFusion()
        var rng = SeededRandom(seed: 3)
        var pushed: [(Double, Double)] = []
        var out: [(time: Double, bpm: Double)] = []
        for t in grid(0, 120) where !(50..<58).contains(t) {
            let bpm = heartRate(t, &rng)
            pushed.append((t, bpm))
            fusion.push(.hr, time: t, value: bpm)
            out += fusion.drain()
        }
        #expect(out.count == pushed.count)
        #expect(zip(out, pushed).allSatisfy { $0.time == $1.0 && $0.bpm == $1.1 })
    }

    /// Heart rate and a pulse channel that follows the breath inverted, run for `seconds`; the fusion afterwards.
    private func correlatedRun(seconds: Double = 120, seed: UInt64 = 5, pulse: (Double, inout SeededRandom) -> Double) -> RespiratoryFusion {
        var fusion = RespiratoryFusion()
        var rng = SeededRandom(seed: seed)
        for t in grid(0, seconds) {
            fusion.push(.hr, time: t, value: heartRate(t, &rng))
            // One pulse a second.
            if Int(t * 10) % 10 == 0 { fusion.push(.pulse, time: t, value: pulse(t, &rng)) }
            _ = fusion.drain()
        }
        return fusion
    }

    @Test func aCorrelatedChannelGainsWeightAndItsSign() {
        let fusion = correlatedRun { t, rng in 1000 - 80 * sin(2 * .pi * t / 6) + 10 * rng.gaussian() }
        let pulse = fusion.weights[.pulse] ?? 0
        let hr = fusion.weights[.hr] ?? 0
        #expect(pulse / (pulse + hr) > 0.15)
        #expect(fusion.summary.meanShare(.pulse) > 0.05)
        let channel = fusion.channel(.pulse)!
        #expect(channel.correlation < -0.5)
        // σ_hr / σ_pulse ≈ 4 / 80 = 0.05 (the held pulse steps shrink its smoothed spread a little).
        #expect(abs(channel.scale - 0.05) / 0.05 < 0.25)
    }

    @Test(arguments: [5, 6, 7] as [UInt64])
    func anUncorrelatedChannelStaysNearZero(seed: UInt64) {
        let fusion = correlatedRun(seed: seed) { _, rng in 1000 + 80 * rng.gaussian() }
        let pulse = fusion.weights[.pulse] ?? 0
        let hr = fusion.weights[.hr] ?? 0
        #expect(pulse / (pulse + hr) < 0.05)
    }

    @Test func aStalledChannelDoesntStallTheOutput() {
        var fusion = RespiratoryFusion()
        var rng = SeededRandom(seed: 7)
        var maxLag = 0.0
        var lastOut = 0.0
        for t in grid(0, 80) {
            fusion.push(.hr, time: t, value: heartRate(t, &rng))
            // The pulse stops at 40 s.
            if t < 40, Int(t * 10) % 10 == 0 { fusion.push(.pulse, time: t, value: 1000 - 80 * sin(2 * .pi * t / 6)) }
            if let last = fusion.drain().last { lastOut = last.time }
            maxLag = max(maxLag, t - lastOut)
        }
        #expect(lastOut == 79.9)
        #expect(maxLag <= RespiratoryFusion.Config().staleSeconds + 1e-9)
    }

    @Test func aReturningChannelRampsIn() {
        // The pulse channel has earned its weight, drops for 8 s, then comes back with a large offset: the ramp and
        // the running median keep the output from stepping.
        var fusion = RespiratoryFusion()
        var rng = SeededRandom(seed: 9)
        var out: [(time: Double, bpm: Double)] = []
        for t in grid(0, 150) {
            fusion.push(.hr, time: t, value: 66 + 4 * sin(2 * .pi * t / 6) + 0.3 * rng.gaussian())
            let missing = (90..<98).contains(t)
            if !missing, Int(t * 10) % 10 == 0 {
                fusion.push(.pulse, time: t, value: (t >= 98 ? 3000 : 1000) - 80 * sin(2 * .pi * t / 6))
            }
            out += fusion.drain()
        }
        let steps = zip(out, out.dropFirst()).filter { $0.0.time >= 85 }.map { abs($1.bpm - $0.bpm) }
        #expect(fusion.summary.meanShare(.pulse) > 0.05)
        // Heart rate's own noise steps it up to ~1.5 bpm; a pulse read against its old level would add ~100.
        #expect(steps.max()! < 2.5)
        #expect(out.filter { $0.time >= 85 }.allSatisfy { abs($0.bpm - 66) < 8 })
    }
}

