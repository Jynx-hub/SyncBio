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
}
