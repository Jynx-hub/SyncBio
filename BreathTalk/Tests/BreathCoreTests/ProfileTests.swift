import Foundation
import Testing
@testable import BreathCore

@Suite struct ProfileTests {
    // MARK: Detector prior and cap

    /// Flat heart rate with seeded noise, an optional noisy stretch, and raised-cosine bumps, on the 10 Hz grid.
    private func run(_ config: BreathEventDetector.Config, until end: Double = 120,
                     noise: (Double) -> Double = { _ in 0.3 }, bumps: [(center: Double, fwhm: Double, height: Double)] = [],
                     sigmaAt: Double? = nil) -> (events: [BreathEvent], detector: BreathEventDetector, sigmaAt: Double?) {
        var detector = BreathEventDetector(config: config)
        var rng = SplitMix(seed: 7)
        var events: [BreathEvent] = []
        var settledAt: Double?
        var t = 0.0
        while t <= end {
            var bpm = 70.0 + noise(t) * rng.gaussian()
            for bump in bumps where abs(t - bump.center) < bump.fwhm {
                bpm += bump.height * (1 + cos(.pi * (t - bump.center) / bump.fwhm)) / 2
            }
            events += detector.push(time: t, bpm: bpm)
            if settledAt == nil, detector.sigma != nil { settledAt = t }
            t = (t * 10 + 1).rounded() / 10
        }
        return (events, detector, settledAt)
    }

    private let breaths: [(center: Double, fwhm: Double, height: Double)] = [(45, 3, 7), (65, 3, 7), (85, 5, 7), (105, 3, 7)]
    /// σ rises to several bpm while the band is loose or the user fidgets, 10–30 s in.
    private let noisySettle: (Double) -> Double = { t in (10...30).contains(t) ? 20 : 0.3 }

    @Test func withoutAPriorTheDetectorIsUnchanged() throws {
        let plain = run(BreathEventDetector.Config(), bumps: breaths)
        var capped = BreathEventDetector.Config()
        capped.prior = nil
        capped.maxThresholdBpm = nil
        let same = run(capped, bumps: breaths)
        #expect(plain.events == same.events)
        #expect(plain.detector.sigma == same.detector.sigma)
        #expect(try #require(plain.sigmaAt) >= 30)
        #expect(plain.detector.effectiveSettleSeconds == 30)
        #expect(plain.detector.measuredSigma == plain.detector.sigma)
    }

    @Test func aPriorSetsTheNoiseLevelOnceTheBaselineFills() throws {
        var config = BreathEventDetector.Config()
        config.prior = 1.5
        let result = run(config, bumps: breaths)
        let settled = try #require(result.sigmaAt)
        #expect(settled >= 10 && settled < 10.5)
        #expect(result.detector.effectiveSettleSeconds == 10)
        #expect(result.detector.measuredSigma != nil)
        #expect(result.events.count == 4)
    }

    @Test func settleProgressFollowsTheShorterSettle() {
        var config = BreathEventDetector.Config()
        config.prior = 1.5
        var detector = BreathEventDetector(config: config)
        _ = detector.push(time: 0, bpm: 70)
        _ = detector.push(time: 5, bpm: 70)
        #expect(abs(detector.settleProgress - 0.5) < 1e-9)
    }

    @Test func aNoisySettleCanRaiseThePriorOnlyHalfAgain() throws {
        var config = BreathEventDetector.Config()
        config.prior = 1.5
        config.priorRange = ProfileCaps.priorRange
        let result = run(config, noise: noisySettle)
        let measured = try #require(result.detector.measuredSigma)
        #expect(measured > 3, "the raw measurement keeps the noise")
        #expect(abs(try #require(result.detector.sigma) - 2.25) < 1e-9)
    }

    @Test func aPriorThatIsTooHighIsRefinedDown() throws {
        var config = BreathEventDetector.Config()
        config.prior = 3
        config.priorRange = ProfileCaps.priorRange
        let result = run(config, noise: { _ in 0.2 })
        #expect(try #require(result.detector.measuredSigma) < 1.5)
        #expect(abs(try #require(result.detector.sigma) - 1.5) < 1e-9)
    }

    @Test func settleCoverageCountsGapsInsideTheMeasuredStretchOnly() throws {
        func coverage(skipping gap: ClosedRange<Double>) throws -> Double {
            var detector = BreathEventDetector()
            var t = 0.0
            while detector.measuredSigma == nil, t < 120 {
                if !gap.contains(t) { _ = detector.push(time: t, bpm: 70 + sin(t)) }
                t = (t * 10 + 1).rounded() / 10
            }
            return try #require(detector.settleCoverage)
        }
        #expect(try coverage(skipping: 200...201) > 0.99)
        #expect(try coverage(skipping: 15...25) < 0.6, "half the 10–30 s window missing")
        #expect(try coverage(skipping: 2...28) > 0.99, "a gap before the stretch σ is measured on")
    }

    @Test func theCapHoldsTheThresholdButNotUnderTheFloor() {
        var config = BreathEventDetector.Config()
        config.fixedSigma = 5
        config.maxThresholdBpm = 6
        #expect(BreathEventDetector(config: config).thresholdHigh == 6)
        config.maxThresholdBpm = 2
        #expect(BreathEventDetector(config: config).thresholdHigh == 4)
        config.fixedSigma = 1
        config.maxThresholdBpm = 8
        #expect(BreathEventDetector(config: config).thresholdHigh == 4)
    }

    @Test func aProfileFindsBreathsANoisySettleHides() throws {
        // Without a profile and with the signal checks that also guard against this (threshold cap, noisy restart) off.
        var unguarded = BreathEventDetector.Config()
        unguarded.maxThresholdBpm = nil
        unguarded.maxSettleSigma = nil
        let plain = run(unguarded, noise: noisySettle, bumps: breaths)
        var config = BreathTalkEngine.Config()
        let profile = UserProfile(name: "test", entries: [.beats: .init(sigmaBpm: 1.5, breathPeakBpm: 7)])
        profile.apply(to: &config)
        let started = run(config.detector, noise: noisySettle, bumps: breaths)
        #expect(plain.events.isEmpty, "the frozen σ puts the threshold above every breath")
        // Counting from 10 s has a price: the fidget itself, 10–30 s in, now reads as breaths too.
        #expect(started.events.filter { $0.start > 31 }.count == 4)
        #expect(try #require(started.detector.thresholdHigh) <= 8)
    }

    // MARK: Apply

    @Test func theEntryFollowsTheSignal() throws {
        let beats = UserProfile.Entry(sigmaBpm: 1.5), hr = UserProfile.Entry(sigmaBpm: 1.0)
        let both = UserProfile(name: "a", entries: [.beats: beats, .hr: hr])
        #expect(both.entry(for: .fixed(.hr))?.0 == .hr)
        #expect(both.entry(for: .auto)?.0 == .beats)
        #expect(both.entry(for: .fixed(.ppg))?.0 == .beats)
        let hrOnly = UserProfile(name: "a", entries: [.hr: hr])
        #expect(hrOnly.entry(for: .auto)?.0 == .hr)
        #expect(hrOnly.entry(for: .fixed(.bbi)) == nil)
        var config = BreathTalkEngine.Config()
        config.signal = .fixed(.bbi)
        #expect(hrOnly.apply(to: &config) == nil)
        #expect(config.detector.prior == nil && config.detector.maxThresholdBpm == BreathEventDetector.Config().maxThresholdBpm)
    }

    @Test func applyClampsTheSavedNoiseAndBreathSize() throws {
        var config = BreathTalkEngine.Config()
        let noisy = UserProfile(name: "a", entries: [.beats: .init(sigmaBpm: 5, breathPeakBpm: 20)])
        let applied = try #require(noisy.apply(to: &config))
        #expect(config.detector.prior == 3)
        #expect(config.detector.maxThresholdBpm == 8)
        #expect(applied.sigma == 3 && applied.thresholdCap == 8)
        let small = UserProfile(name: "a", entries: [.beats: .init(sigmaBpm: 0.01, breathPeakBpm: 3)])
        small.apply(to: &config)
        #expect(config.detector.prior == config.detector.minSigma)
        #expect(config.detector.maxThresholdBpm == 4)
    }

    @Test func onlyLabelledWellApartDurationsMoveTheCutoff() throws {
        let base = SymbolClassifier.heartRate
        var entry = UserProfile.Entry(sigmaBpm: 1.5, feature: "inhale", dotMeasure: 1.6, dashMeasure: 4.0)
        var config = BreathTalkEngine.Config()
        #expect(UserProfile(name: "a", entries: [.beats: entry]).apply(to: &config)?.cutoff == nil, "unlabelled")
        #expect(config.heartRateClassifier.cutoff == base.cutoff)

        entry.labeledDots = 3
        entry.labeledDashes = 3
        let applied = try #require(UserProfile(name: "a", entries: [.beats: entry]).apply(to: &config))
        let expected = (1.6 * 4.0).squareRoot()
        #expect(abs(try #require(applied.cutoff) - expected) < 1e-9)
        #expect(abs(config.heartRateClassifier.cutoff - expected) < 1e-9)

        var kept = BreathTalkEngine.Config()
        UserProfile(name: "a", entries: [.beats: entry]).apply(to: &kept, keepCutoff: true)
        #expect(kept.heartRateClassifier.cutoff == base.cutoff)

        entry.dotMeasure = 4
        entry.dashMeasure = 9
        #expect(entry.learnedCutoff(for: base) == base.cutoff * 1.25, "held within 25%")
        entry.dashMeasure = 5
        #expect(entry.learnedCutoff(for: base) == nil, "too close together")
        entry.dashMeasure = 9
        entry.feature = "width"
        #expect(entry.learnedCutoff(for: base) == nil, "another feature")
    }

    // MARK: Store

    private func tempStore() -> JSONProfileStore {
        JSONProfileStore(directory: FileManager.default.temporaryDirectory.appending(path: "bt-profile-tests-\(UUID().uuidString)"))
    }

    @Test func theStoreRoundTripsListsAndResets() throws {
        let store = tempStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        #expect(store.list().isEmpty)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let profile = UserProfile(name: "steven", updated: date, entries: [
            .beats: .init(sigmaBpm: 1.5, breathPeakBpm: 6.2, feature: "inhale", dotMeasure: 1.7, dashMeasure: 3.9,
                          widthMedian: 4, labeledDots: 4, labeledDashes: 5, runs: 2, settleCoverage: 0.84),
            .hr: .init(sigmaBpm: 1.1),
        ])
        try store.save(profile)
        try store.save(UserProfile(name: "ryan"))
        #expect(store.load("steven") == profile)
        #expect(store.load("STEVEN") == profile)
        #expect(store.list() == ["ryan", "steven"])
        #expect(try store.delete("steven"))
        #expect(try !store.delete("steven"))
        #expect(store.load("steven") == nil)
        #expect(store.list() == ["ryan"])
    }

    @Test func badNamesAreRejected() {
        #expect(throws: ProfileNameError.self) { try JSONProfileStore.validName("../etc") }
        #expect(throws: ProfileNameError.self) { try JSONProfileStore.validName("") }
        #expect(throws: ProfileNameError.self) { try JSONProfileStore.validName(String(repeating: "a", count: 33)) }
        #expect(throws: ProfileNameError.self) { try tempStore().save(UserProfile(name: "a b")) }
        #expect((try? JSONProfileStore.validName("Steven_2")) == "steven_2")
    }

    @Test func corruptOrNewerFilesLoadAsNil() throws {
        let store = tempStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: try store.url(for: "bad"))
        #expect(store.load("bad") == nil)
        var future = UserProfile(name: "future")
        future.version = UserProfile.currentVersion + 1
        try store.save(future)
        #expect(store.load("future") == nil)
        #expect(store.load("missing") == nil)
    }

    // MARK: Learner

    private func breath(peakSigmas: Double, width: Double = 3) -> BreathEvent {
        BreathEvent(start: 0, end: width, width: width, rise: width / 2, climb: width / 2, peak: peakSigmas, origin: .detected)
    }

    @Test func aCleanWarmUpSavesTheMedianBreath() throws {
        var learner = ProfileLearner(feature: .inhale)
        for peak in [3.0, 4.0, 5.0, 6.0, 40.0] {
            learner.record(Symbol(kind: .dot), breath(peakSigmas: peak), sigma: 1.5)
        }
        learner.record(Symbol(kind: .dot), .direct(start: 0, end: 1), sigma: 1.5)
        let outcome = learner.outcome(existing: nil, name: "steven", measuredSigma: 1.6, coverage: 0.84, kind: .beats)
        guard case .saved(let profile, let kind, let entry, let previous) = outcome else { Issue.record("\(outcome)"); return }
        #expect(kind == .beats && previous == 0 && entry.runs == 1)
        #expect(profile.name == "steven" && profile.entries[.beats] == entry)
        #expect(entry.sigmaBpm == 1.6)
        #expect(entry.breathPeakBpm == 7.5, "the median of the peaks, in bpm")
        #expect(entry.settleCoverage == 0.84)
        #expect(entry.labeledDots == 0 && entry.dotMeasure != nil && entry.dashMeasure == nil)
    }

    @Test func aNoisyOrGappyWarmUpIsSkipped() {
        let learner = ProfileLearner(feature: .inhale)
        #expect(learner.outcome(existing: nil, name: "a", measuredSigma: 6.1, coverage: 0.9, kind: .beats)
                == .skipped("warm-up too noisy (σ 6.1 > 3.0 bpm)"))
        #expect(learner.outcome(existing: nil, name: "a", measuredSigma: 2, coverage: 0.42, kind: .beats)
                == .skipped("warm-up had gaps (42% < 50%)"))
        #expect(learner.outcome(existing: nil, name: "a", measuredSigma: nil, coverage: nil, kind: .beats) == .skipped("never settled"))
        #expect(learner.outcome(existing: nil, name: "a", measuredSigma: 2, coverage: 0.9, kind: nil) == .skipped("no heart-rate source"))
    }

    @Test func fewBreathsKeepTheOldSizeAndUpdatesBlend() throws {
        let old = UserProfile(name: "a", entries: [.beats: .init(sigmaBpm: 2, breathPeakBpm: 6, runs: 3)])
        var learner = ProfileLearner(feature: .inhale)
        learner.record(Symbol(kind: .dash), breath(peakSigmas: 10), sigma: 1)
        guard case .saved(_, _, let few, let previous) = learner.outcome(existing: old, name: "a", measuredSigma: 1, coverage: 1, kind: .beats)
        else { Issue.record("not saved"); return }
        #expect(previous == 3 && few.runs == 4)
        #expect(few.sigmaBpm == 1.5, "half old, half new")
        #expect(few.breathPeakBpm == 6, "under 4 breaths: kept")
        for _ in 0..<4 { learner.record(Symbol(kind: .dot), breath(peakSigmas: 10), sigma: 1) }
        guard case .saved(_, _, let many, _) = learner.outcome(existing: old, name: "a", measuredSigma: 1, coverage: 1, kind: .beats)
        else { Issue.record("not saved"); return }
        #expect(many.breathPeakBpm == 8)
    }

    @Test func labelledTrialsFillTheDotAndDashMedians() throws {
        func trial(_ letter: String, _ code: String, measures: [Double]) -> AccuracyTrial {
            let target = AccuracyTarget(code: code, letter: letter)
            let breaths = zip(target.symbols, measures).map { kind, m in
                AccuracyBreath(Symbol(kind: kind, measure: m), BreathEvent(start: 0, end: m, width: m, rise: m / 1.5,
                                                                          climb: m, peak: 4, origin: .detected), expected: kind)
            }
            return AccuracyTrial(index: 0, target: target, breaths: breaths, closeReason: .complete, promptedAt: 0, closedAt: 10)
        }
        var learner = ProfileLearner(feature: .inhale)
        learner.recordTrials([trial("A", ".-", measures: [1.5, 4.0]), trial("N", "-.", measures: [4.2, 1.7]),
                              trial("E", ".", measures: [1.6]), trial("T", "-", measures: [3.8]),
                              trial("M", "--", measures: [4.0])], sigma: 1.5)
        guard case .saved(_, _, let entry, _) = learner.outcome(existing: nil, name: "a", measuredSigma: 1.5, coverage: 1, kind: .beats)
        else { Issue.record("not saved"); return }
        #expect(entry.labeledDots == 3 && entry.labeledDashes == 3, "the short M trial is left out")
        #expect(entry.dotMeasure == 1.6 && entry.dashMeasure == 4.0)
        #expect(entry.breathPeakBpm == 6)
        #expect(entry.learnedCutoff(for: .heartRate) != nil)
    }

    // MARK: End to end

    @Test func aSimulatedRunBuildsAProfileThatStillDecodes() throws {
        let simulation = try BreathSimulation.run(script: "HI", seed: 1)
        func play(_ config: BreathTalkEngine.Config)
            -> (spoken: [String], engine: BreathTalkEngine, learner: ProfileLearner, settledAt: Double?) {
            let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
            var learner = ProfileLearner(feature: config.heartRateClassifier.feature)
            var spoken: [String] = []
            var settledAt: Double?
            for event in simulation.events {
                defer { if settledAt == nil, !engine.isSettling, engine.pipeline.sawSamples { settledAt = engine.now } }
                for output in engine.handle(event) {
                    if case .effect(.speak(let text)) = output { spoken.append(text) }
                    if case .symbol(let symbol, let breath) = output {
                        learner.record(symbol, breath, sigma: engine.pipeline.detector.sigma)
                    }
                }
            }
            return (spoken, engine, learner, settledAt)
        }
        let first = play(BreathTalkEngine.Config())
        #expect(first.spoken == ["hi"])
        let detector = first.engine.pipeline.detector
        let outcome = first.learner.outcome(existing: nil, name: "sim", measuredSigma: detector.measuredSigma,
                                            coverage: detector.settleCoverage,
                                            kind: first.engine.pipeline.activeSignal.map(ProfileKind.init))
        guard case .saved(let profile, .beats, let entry, _) = outcome else { Issue.record("\(outcome)"); return }
        #expect(entry.breathPeakBpm != nil)

        var config = BreathTalkEngine.Config()
        _ = try #require(profile.apply(to: &config))
        let second = play(config)
        #expect(second.spoken == ["hi"])
        #expect(second.engine.pipeline.detector.measuredSigma != nil)
        #expect(second.engine.pipeline.detector.effectiveSettleSeconds == 10)
        // The simulated band's first beat comes a few seconds after the first tick: count from there.
        #expect(try #require(first.settledAt) - (try #require(second.settledAt)) >= 19, "settles 20 s sooner")
    }
}

/// Deterministic noise for the detector tests.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func uniform() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func gaussian() -> Double {
        let u = max(uniform(), 1e-12), v = uniform()
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}
