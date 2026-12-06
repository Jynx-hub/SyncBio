import Foundation

/// Which heart-rate stream a profile entry was measured on: beats (the band's intervals, or PPG beats) or the band's
/// once-a-second heart rate, which the band smooths, so its noise level and breath sizes differ.
public enum ProfileKind: String, Codable, Sendable, CaseIterable {
    case beats
    case hr

    public init(_ signal: HeartSignal) {
        self = signal == .hr ? .hr : .beats
    }
}

/// The limits that keep a bad profile from hurting a run.
public enum ProfileCaps {
    /// A saved σ is used up to this (bpm). Clean band warm-ups measured 1.5–2.0; tonight's noisy settles froze at 4–6.
    public static let maxSigma = 3.0
    /// The settle's own measurement may move σ to this range times the prior.
    public static let priorRange = 0.5...1.5
    /// The threshold cap is this fraction of the user's typical breath size…
    public static let thresholdShareOfBreath = 0.6
    /// …held within this range (bpm). Real breath swings on the band were 3–8 bpm.
    public static let thresholdCapRange = 4.0...8.0
    /// A warm-up is clean when its measured σ is at most this (bpm), so a saved σ is never clipped by `maxSigma`…
    /// On the 2026-12-05 band recordings clean settles measured 1.5–2.6 and noisy ones 3.9–6.8.
    public static let cleanSigma = 3.0
    /// …and at least this share of grid samples arrived over the stretch it was measured on. Auto flipping between
    /// beats and heart rate mid-settle left 55% on the cleanest recording (σ 1.5).
    public static let cleanCoverage = 0.5
    /// Breath size is learned from at least this many breaths.
    public static let minBreaths = 4
    /// A learned dot/dash cutoff needs this many labelled dots and dashes…
    public static let minLabeled = 3
    /// …dashes measuring at least this many times the dots…
    public static let minDashDotRatio = 1.4
    /// …and stays within this share of the default cutoff.
    public static let cutoffShift = 0.25

    public static func sigma(_ saved: Double, minSigma: Double) -> Double {
        min(max(saved, minSigma), maxSigma)
    }

    public static func thresholdCap(breathPeakBpm: Double) -> Double {
        min(max(thresholdShareOfBreath * breathPeakBpm, thresholdCapRange.lowerBound), thresholdCapRange.upperBound)
    }
}

/// One person's breathing, learned from earlier runs: the resting noise level, the size of a deliberate breath, and
/// how long dots and dashes measure. A run started from it can count breaths once the baseline fills, instead of after
/// a 30 s settle that a loose band or a fidget can spoil.
public struct UserProfile: Codable, Sendable, Equatable {
    public static let currentVersion = 1

    public struct Entry: Codable, Sendable, Equatable {
        /// Resting noise level (bpm).
        public var sigmaBpm: Double
        /// Median peak of a deliberate breath above baseline (bpm).
        public var breathPeakBpm: Double?
        /// The classifier feature the measures below are in.
        public var feature: String?
        /// Median dot and dash measure (seconds).
        public var dotMeasure: Double?
        public var dashMeasure: Double?
        /// Median width at half peak (seconds), for display.
        public var widthMedian: Double?
        /// How many of the dot and dash measures came from labelled accuracy trials; only those move the cutoff.
        public var labeledDots: Int
        public var labeledDashes: Int
        /// Runs blended into this entry.
        public var runs: Int
        /// Share of the last clean warm-up's samples that arrived (0…1).
        public var settleCoverage: Double

        public init(sigmaBpm: Double, breathPeakBpm: Double? = nil, feature: String? = nil, dotMeasure: Double? = nil,
                    dashMeasure: Double? = nil, widthMedian: Double? = nil, labeledDots: Int = 0, labeledDashes: Int = 0,
                    runs: Int = 1, settleCoverage: Double = 1) {
            self.sigmaBpm = sigmaBpm
            self.breathPeakBpm = breathPeakBpm
            self.feature = feature
            self.dotMeasure = dotMeasure
            self.dashMeasure = dashMeasure
            self.widthMedian = widthMedian
            self.labeledDots = labeledDots
            self.labeledDashes = labeledDashes
            self.runs = runs
            self.settleCoverage = settleCoverage
        }

        /// The cutoff the labelled measures support for `classifier`, if they're enough and well apart: the geometric
        /// mean of the dot and dash medians, within `cutoffShift` of the classifier's own.
        public func learnedCutoff(for classifier: SymbolClassifier) -> Double? {
            guard feature == classifier.feature.rawValue, labeledDots >= ProfileCaps.minLabeled,
                  labeledDashes >= ProfileCaps.minLabeled, let dot = dotMeasure, let dash = dashMeasure, dot > 0,
                  dash >= ProfileCaps.minDashDotRatio * dot else { return nil }
            let shift = ProfileCaps.cutoffShift
            return min(max((dot * dash).squareRoot(), classifier.cutoff * (1 - shift)), classifier.cutoff * (1 + shift))
        }
    }

    /// What applying a profile set, for the start line.
    public struct Applied: Sendable, Equatable {
        public var kind: ProfileKind
        public var sigma: Double
        public var thresholdCap: Double?
        public var cutoff: Double?
        public var runs: Int
        public var breathPeakBpm: Double?
    }

    public var version = UserProfile.currentVersion
    public var name: String
    public var updated: Date
    public var entries: [ProfileKind: Entry]
    /// The calibrated cross-off minimum peak (σ) from `breathtalk calibrate`. Top level, not in `Entry`: a profile made
    /// only by calibration has no σ entry. Nil until calibrated.
    public var crossOffMinPeak: Double?

    public init(name: String, updated: Date = Date(), entries: [ProfileKind: Entry] = [:], crossOffMinPeak: Double? = nil) {
        self.name = name
        self.updated = updated
        self.entries = entries
        self.crossOffMinPeak = crossOffMinPeak
    }

    /// The kind a run on `signal` starts from: the band's heart rate when fixed to it, beats otherwise.
    public static func kind(for signal: SignalMode) -> ProfileKind {
        signal == .fixed(.hr) ? .hr : .beats
    }

    /// The entry for `signal`; auto, bbi and ppg fall back to the heart-rate entry when there's no beats one.
    public func entry(for signal: SignalMode) -> (ProfileKind, Entry)? {
        let kind = Self.kind(for: signal)
        if let entry = entries[kind] { return (kind, entry) }
        if kind == .beats, signal == .auto, let entry = entries[.hr] { return (.hr, entry) }
        return nil
    }

    /// Starts `config`'s detector from the saved noise level, caps its threshold at the saved breath size, and with
    /// enough labelled trials moves the dot/dash cutoff (unless `keepCutoff`). Nil, and `config` untouched, when there's
    /// no entry for its signal.
    @discardableResult
    public func apply(to config: inout BreathTalkEngine.Config, keepCutoff: Bool = false) -> Applied? {
        guard let (kind, entry) = entry(for: config.signal) else { return nil }
        let sigma = ProfileCaps.sigma(entry.sigmaBpm, minSigma: config.detector.minSigma)
        config.detector.prior = sigma
        config.detector.priorRange = ProfileCaps.priorRange
        let cap = entry.breathPeakBpm.map(ProfileCaps.thresholdCap(breathPeakBpm:))
        if let cap { config.detector.maxThresholdBpm = cap }  // else the detector's default cap stays
        var cutoff: Double?
        if !keepCutoff {
            if kind == .hr, let learned = entry.learnedCutoff(for: config.perSecondHRClassifier) {
                config.perSecondHRClassifier = SymbolClassifier(feature: config.perSecondHRClassifier.feature, cutoff: learned)
                cutoff = learned
            } else if kind == .beats, let learned = entry.learnedCutoff(for: config.heartRateClassifier) {
                config.heartRateClassifier = SymbolClassifier(feature: config.heartRateClassifier.feature, cutoff: learned)
                cutoff = learned
            }
        }
        return Applied(kind: kind, sigma: sigma, thresholdCap: cap, cutoff: cutoff, runs: entry.runs,
                       breathPeakBpm: entry.breathPeakBpm)
    }

    /// Sets cross-off's minimum peak to the calibrated one, unless `explicit` (--min-peak was given) or `config` isn't
    /// the cross-off game. Returns what it set, nil when it left `config` alone.
    @discardableResult
    public func applyCrossOffMinPeak(to config: inout BreathTalkEngine.Config, explicit: Bool) -> Double? {
        guard !explicit, config.mode == .game, config.game.select == .crossoff, let crossOffMinPeak else { return nil }
        config.crossOffMinPeak = crossOffMinPeak
        return crossOffMinPeak
    }

    // Entries keyed by kind name, so the file reads `"beats": {…}` rather than an array of pairs.
    private enum CodingKeys: String, CodingKey { case version, name, updated, entries, crossOffMinPeak }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        name = try c.decode(String.self, forKey: .name)
        updated = try c.decode(Date.self, forKey: .updated)
        let raw = try c.decode([String: Entry].self, forKey: .entries)
        entries = Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in ProfileKind(rawValue: key).map { ($0, value) } })
        crossOffMinPeak = try c.decodeIfPresent(Double.self, forKey: .crossOffMinPeak)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(name, forKey: .name)
        try c.encode(updated, forKey: .updated)
        try c.encode(Dictionary(uniqueKeysWithValues: entries.map { ($0.key.rawValue, $0.value) }), forKey: .entries)
        try c.encodeIfPresent(crossOffMinPeak, forKey: .crossOffMinPeak)
    }
}
