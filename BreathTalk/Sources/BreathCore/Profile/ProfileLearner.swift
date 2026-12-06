import Foundation

/// Collects one run's breaths and, once its warm-up is known to be clean, turns them into a profile update.
public struct ProfileLearner: Sendable {
    public enum Outcome: Sendable, Equatable {
        /// `entry` is the updated entry for `kind`, already in `profile`; `previousRuns` is its count before.
        case saved(UserProfile, kind: ProfileKind, entry: UserProfile.Entry, previousRuns: Int)
        case skipped(String)
    }

    /// The classifier feature dot and dash measures are taken in.
    public let feature: SymbolClassifier.Feature
    /// Peaks of detected breaths (bpm above baseline).
    public private(set) var peaks: [Double] = []
    public private(set) var widths: [Double] = []
    /// Measures by the kind they were classified as (unlabelled) or asked for (labelled).
    public private(set) var measures: [SymbolKind: [Double]] = [:]
    public private(set) var labeled: [SymbolKind: [Double]] = [:]

    public init(feature: SymbolClassifier.Feature) {
        self.feature = feature
    }

    /// A breath from an ordinary run, as the classifier read it. `sigma` is the detector's noise level when it counted
    /// (peaks are kept in σ units).
    public mutating func record(_ symbol: Symbol, _ breath: BreathEvent, sigma: Double?) {
        guard breath.origin == .detected, let sigma else { return }
        peaks.append(breath.peak * sigma)
        widths.append(breath.width)
        measures[symbol.kind, default: []].append(breath.measure(feature))
    }

    /// A breath from an accuracy trial whose prompt asked for `expected`.
    public mutating func recordLabeled(_ expected: SymbolKind, _ breath: BreathEvent, sigma: Double?) {
        guard breath.origin == .detected, let sigma else { return }
        peaks.append(breath.peak * sigma)
        widths.append(breath.width)
        labeled[expected, default: []].append(breath.measure(feature))
    }

    /// Every breath of the scored trials that brought exactly as many breaths as their target asked for.
    public mutating func recordTrials(_ trials: [AccuracyTrial], sigma: Double?) {
        for trial in trials where trial.breaths.count == trial.target.symbols.count {
            for breath in trial.breaths {
                guard let expected = breath.expected.flatMap({ $0.first }).flatMap(SymbolKind.init(rawValue:)) else { continue }
                let event = BreathEvent(start: breath.start, end: breath.end, width: breath.width, rise: breath.rise,
                                        climb: breath.climb, peak: breath.peak, origin: .detected)
                recordLabeled(expected, event, sigma: sigma)
            }
        }
    }

    /// Why this run's warm-up can't update a profile, or nil if it can.
    public static func skipReason(measuredSigma: Double?, coverage: Double?) -> String? {
        guard let sigma = measuredSigma else { return "never settled" }
        if sigma > ProfileCaps.cleanSigma {
            return String(format: "warm-up too noisy (σ %.1f > %.1f bpm)", sigma, ProfileCaps.cleanSigma)
        }
        let share = coverage ?? 0
        if share < ProfileCaps.cleanCoverage {
            return String(format: "warm-up had gaps (%.0f%% < %.0f%%)", share * 100, ProfileCaps.cleanCoverage * 100)
        }
        return nil
    }

    /// The profile `existing` (or a new one called `name`) updated from this run, measured on `kind`, if its warm-up
    /// was clean. An existing entry is blended half and half, so one odd run can't wipe a good profile.
    public func outcome(existing: UserProfile?, name: String, measuredSigma: Double?, coverage: Double?,
                        kind: ProfileKind?, date: Date = Date()) -> Outcome {
        if let reason = Self.skipReason(measuredSigma: measuredSigma, coverage: coverage) { return .skipped(reason) }
        guard let sigma = measuredSigma, let kind else { return .skipped("no heart-rate source") }
        let coverage = coverage ?? 0
        var profile = existing ?? UserProfile(name: name)
        profile.updated = date
        let old = profile.entries[kind]
        func blend(_ a: Double?, _ b: Double?) -> Double? {
            switch (a, b) {
            case let (a?, b?): (a + b) / 2
            case let (a?, nil): a
            case let (nil, b): b
            }
        }
        var entry = old ?? UserProfile.Entry(sigmaBpm: sigma, runs: 0)
        entry.sigmaBpm = old == nil ? sigma : (entry.sigmaBpm + sigma) / 2
        entry.settleCoverage = coverage
        entry.runs += 1
        if peaks.count >= ProfileCaps.minBreaths { entry.breathPeakBpm = blend(old?.breathPeakBpm, Self.median(peaks)) }
        if !widths.isEmpty { entry.widthMedian = blend(old?.widthMedian, Self.median(widths)) }

        let sameFeature = old?.feature == nil || old?.feature == feature.rawValue
        let newDots = labeled[.dot] ?? [], newDashes = labeled[.dash] ?? []
        if !newDots.isEmpty || !newDashes.isEmpty {
            // Labelled trials: blend with earlier labelled measures in the same feature, else replace.
            let keep = sameFeature && entry.labeledDots + entry.labeledDashes > 0
            entry.dotMeasure = keep ? blend(entry.dotMeasure, Self.median(newDots)) : Self.median(newDots)
            entry.dashMeasure = keep ? blend(entry.dashMeasure, Self.median(newDashes)) : Self.median(newDashes)
            entry.labeledDots = (keep ? entry.labeledDots : 0) + newDots.count
            entry.labeledDashes = (keep ? entry.labeledDashes : 0) + newDashes.count
            entry.feature = feature.rawValue
        } else if !sameFeature || entry.labeledDots + entry.labeledDashes == 0 {
            // Unlabelled breaths are kept for display, never over labelled ones.
            let dots = measures[.dot] ?? [], dashes = measures[.dash] ?? []
            if !dots.isEmpty || !dashes.isEmpty {
                entry.dotMeasure = Self.median(dots) ?? (sameFeature ? entry.dotMeasure : nil)
                entry.dashMeasure = Self.median(dashes) ?? (sameFeature ? entry.dashMeasure : nil)
                entry.labeledDots = 0
                entry.labeledDashes = 0
                entry.feature = feature.rawValue
            }
        }
        profile.entries[kind] = entry
        return .saved(profile, kind: kind, entry: entry, previousRuns: old?.runs ?? 0)
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }
}
