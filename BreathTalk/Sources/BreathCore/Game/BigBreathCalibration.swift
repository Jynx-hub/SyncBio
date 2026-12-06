import Foundation

/// Per-user big-breath calibration: measures one person's normal and big breaths (peaks in σ, the same σ cross-off
/// uses) and picks a minimum peak between them. Uncalibrated users keep `CrossOffOptions.defaultMinPeak`.
public enum BigBreathCalibration {
    /// The minimum peaks a calibration may pick (σ).
    public static let range = 2.5...10.0
    /// The lowest normal level (σ): around the detector's start level, where a breath that never formed stayed below.
    public static let normalFloor = 2.0
    /// A big breath must peak at least this many times the normal level.
    public static let minSeparation = 1.25
    /// The threshold's weight on the big level (the rest on normal), biased toward normal: big breaths taken in use
    /// (heart rate up, mind on the cards) peak lower than the rested ones calibration measures. With the band's slow
    /// heart response in the simulated wearer, 0.6 put the level above most in-use breaths; 0.3 picks every card on the
    /// simulated band and the most on the real band's timing.
    public static let bigWeight = 0.3
    /// The highest level a calibration picks while normal breaths sit well under it (`CrossOffOptions.defaultMinPeak`):
    /// calibration lowers the bar for small breathers, but a rested calibration that peaked high mustn't lift it past
    /// the breaths taken in use. Normal breaths near it push the cap to `minSeparation` above them instead.
    public static let ceiling = CrossOffOptions.defaultMinPeak
    /// Big prompts that must produce a detected breath.
    public static let minBigBreaths = 2
    /// The engine's minimum peak while measuring (`CrossOffOptions.applyCalibration`): no breath reaches it, so every
    /// detected breath comes back as `.smallBreath` with its peak.
    public static let measuringMinPeak = 1e9

    public enum Failure: Equatable, Sendable {
        case tooFewBigBreaths(found: Int)
        case poorSeparation(normal: Double, big: Double)
        case outsideRange(threshold: Double)
        /// The quiet start never produced a baseline (the cap was reached with no σ to adopt).
        case unsettled

        public var text: String {
            switch self {
            case .tooFewBigBreaths(let found):
                "only \(found) big breath\(found == 1 ? "" : "s") detected (need \(BigBreathCalibration.minBigBreaths))"
            case .poorSeparation(let normal, let big):
                "big breaths (\(Self.sigma(big))) aren't clearly bigger than normal ones (\(Self.sigma(normal))); "
                    + "make each big breath deeper and longer"
            case .outsideRange(let threshold):
                "the level found (\(Self.sigma(threshold))) doesn't sit between normal and big breaths"
            case .unsettled:
                "hold still, signal too noisy"
            }
        }

        private static func sigma(_ value: Double) -> String { String(format: "%.1fσ", value) }
    }

    public struct Result: Equatable, Sendable {
        /// Normal breathing's level (σ), never under `normalFloor`.
        public var normalLevel: Double
        /// The median big breath (σ); nil when no big breath was detected.
        public var bigLevel: Double?
        /// The minimum peak: the calibrated one, the suggested one on a failure that still found one, otherwise
        /// `CrossOffOptions.defaultMinPeak`.
        public var minPeak: Double
        public var failure: Failure?
        /// A level between normal and big breaths (in (normal, big]), found even when separation was poor; nil when
        /// none exists (too few big breaths, big not above normal, or clamping pushed it out).
        public var suggested: Double?
        public var calibrated: Bool { failure == nil }

        /// This result with its suggested level accepted as calibrated ("Use anyway"); nil when there's no suggestion.
        public func acceptingSuggestion() -> Result? {
            guard let suggested else { return nil }
            var accepted = self
            accepted.minPeak = suggested
            accepted.failure = nil
            return accepted
        }
    }

    /// `normalPeaks`: detected breaths while breathing normally. `normalRises`: the highest rise of each candidate
    /// that formed then (most normal breaths never get detected). `bigPeaks`: the largest detected peak per big prompt.
    public static func compute(normalPeaks: [Double], normalRises: [Double], bigPeaks: [Double]) -> Result {
        // The median over detected peaks and rises together, so one fidget can't move it.
        let normal = max(normalFloor, RobustStats.median(normalPeaks + normalRises) ?? normalFloor)
        let big = RobustStats.median(bigPeaks)
        func failed(_ failure: Failure, suggested: Double? = nil) -> Result {
            Result(normalLevel: normal, bigLevel: big, minPeak: suggested ?? CrossOffOptions.defaultMinPeak,
                   failure: failure, suggested: suggested)
        }
        guard let big, bigPeaks.count >= minBigBreaths else { return failed(.tooFewBigBreaths(found: bigPeaks.count)) }
        let mid = min((1 - bigWeight) * normal + bigWeight * big, max(ceiling, minSeparation * normal))
        let threshold = min(max(mid, range.lowerBound), range.upperBound)
        let suggested = normal < threshold && threshold <= big ? threshold : nil
        guard big >= minSeparation * normal else {
            return failed(.poorSeparation(normal: normal, big: big), suggested: suggested)
        }
        guard let suggested else { return failed(.outsideRange(threshold: threshold)) }
        return Result(normalLevel: normal, bigLevel: big, minPeak: suggested, failure: nil, suggested: suggested)
    }
}

/// The calibration run: settle, breathe normally, then a few big breaths with rests between. Feed it the engine's
/// outputs (from a config made with `CrossOffOptions.applyCalibration`) and `crossOffFormingPeak` on every event/tick.
public struct BigBreathCalibrationSession: Sendable {
    public struct Timing: Sendable, Equatable {
        public var normalSeconds: Double
        public var bigWindowSeconds: Double
        public var bigCount: Int
        public var restSeconds: Double
        /// How long a big window stays open past its end for a breath still forming to report its peak.
        public var formingGrace: Double
        /// Give up waiting for a baseline after this many seconds on the session clock, so a noisy start can't hang.
        public var maxSettleSeconds: Double

        public init(normalSeconds: Double = 20, bigWindowSeconds: Double = 8, bigCount: Int = 3, restSeconds: Double = 4,
                    formingGrace: Double = 4, maxSettleSeconds: Double = 30) {
            self.normalSeconds = normalSeconds
            self.bigWindowSeconds = bigWindowSeconds
            self.bigCount = bigCount
            self.restSeconds = restSeconds
            self.formingGrace = formingGrace
            self.maxSettleSeconds = maxSettleSeconds
        }
    }

    public enum Phase: Equatable, Sendable {
        case settling
        case normal(remaining: Double)
        case big(index: Int, remaining: Double)
        case rest(next: Int, remaining: Double)
        case done(BigBreathCalibration.Result)
    }

    public let timing: Timing
    public private(set) var phase: Phase = .settling
    /// The largest detected peak of each big window so far (nil: none detected), in order.
    public private(set) var bigPeaksSoFar: [Double?] = []
    /// Seconds on the session clock since settling began (0 until the first `update`). Counts up; settle has no fixed length.
    public private(set) var settleElapsed: Double = 0

    /// Planned length of the scripted steps after settle (normal + big windows + the rest after each).
    public var measuringDuration: Double {
        timing.normalSeconds + Double(timing.bigCount) * (timing.bigWindowSeconds + timing.restSeconds)
    }

    /// How far the scripted steps have run, 0…1, from the session clock (`phase` remaining). 0 while settling, 1 when done.
    public var progress: Double {
        let total = measuringDuration
        guard total > 0 else { if case .done = phase { return 1 }; return 0 }
        let elapsed: Double
        switch phase {
        case .settling:
            return 0
        case .normal(let remaining):
            elapsed = timing.normalSeconds - remaining
        case .big(let index, let remaining):
            elapsed = timing.normalSeconds
                + Double(index) * (timing.bigWindowSeconds + timing.restSeconds)
                + timing.bigWindowSeconds - remaining
        case .rest(let next, let remaining):
            elapsed = timing.normalSeconds
                + Double(next) * (timing.bigWindowSeconds + timing.restSeconds)
                - remaining
        case .done:
            return 1
        }
        return min(1, max(0, elapsed / total))
    }

    private var normalPeaks: [Double] = []
    private var normalRises: [Double] = []
    /// The highest rise of the candidate forming now, in the normal phase.
    private var episodeRise: Double?
    /// The largest detected peak in the open big window.
    private var windowPeak: Double?
    /// When the current phase ends.
    private var phaseEnd = 0.0
    /// Session clock when settling first appeared, for `settleElapsed`.
    private var settleStartedAt: Double?

    public init(timing: Timing = Timing()) {
        self.timing = timing
    }

    public mutating func update(now: Double, settling: Bool, outputs: [EngineOutput], formingPeak: Double?) {
        if case .settling = phase {
            if settleStartedAt == nil { settleStartedAt = now }
            settleElapsed = max(0, now - (settleStartedAt ?? now))
            if !settling {
                phaseEnd = now + timing.normalSeconds
                phase = .normal(remaining: timing.normalSeconds)
            } else if settleElapsed >= timing.maxSettleSeconds {
                phase = .done(BigBreathCalibration.Result(
                    normalLevel: BigBreathCalibration.normalFloor, bigLevel: nil,
                    minPeak: CrossOffOptions.defaultMinPeak, failure: .unsettled))
                return
            } else {
                return
            }
        }
        let peaks = outputs.compactMap { output -> Double? in
            if case .signal(.smallBreath(let peak, _)) = output { peak } else { nil }
        }
        switch phase {
        case .settling, .done:
            return
        case .normal:
            normalPeaks += peaks
            if let formingPeak {
                episodeRise = max(episodeRise ?? formingPeak, formingPeak)
            } else {
                endEpisode()
            }
            if now >= phaseEnd {
                endEpisode()
                startBig(0, now: now)
            } else {
                phase = .normal(remaining: phaseEnd - now)
            }
        case .big(let index, _):
            if let top = peaks.max() { windowPeak = max(windowPeak ?? top, top) }
            let waitingForPeak = formingPeak != nil && now < phaseEnd + timing.formingGrace
            guard now >= phaseEnd, !waitingForPeak else {
                phase = .big(index: index, remaining: max(0, phaseEnd - now))
                return
            }
            bigPeaksSoFar.append(windowPeak)
            windowPeak = nil
            // A rest follows every big breath, the last one too: it is where a late peak still counts.
            phaseEnd = now + timing.restSeconds
            phase = .rest(next: index + 1, remaining: timing.restSeconds)
        case .rest(let next, _):
            // A big breath's peak can report after its window closed (the heart responds seconds after the breath, and
            // the band adds its own delay): one reported in the rest belongs to the breath just taken.
            if let top = peaks.max(), bigPeaksSoFar.indices.contains(next - 1) {
                bigPeaksSoFar[next - 1] = max(bigPeaksSoFar[next - 1] ?? top, top)
            }
            if now >= phaseEnd, next < timing.bigCount {
                startBig(next, now: now)
            } else if now >= phaseEnd {
                phase = .done(BigBreathCalibration.compute(normalPeaks: normalPeaks, normalRises: normalRises,
                                                           bigPeaks: bigPeaksSoFar.compactMap { $0 }))
            } else {
                phase = .rest(next: next, remaining: phaseEnd - now)
            }
        }
    }

    private mutating func endEpisode() {
        if let rise = episodeRise { normalRises.append(rise) }
        episodeRise = nil
    }

    private mutating func startBig(_ index: Int, now: Double) {
        phaseEnd = now + timing.bigWindowSeconds
        windowPeak = nil
        phase = .big(index: index, remaining: timing.bigWindowSeconds)
    }
}
