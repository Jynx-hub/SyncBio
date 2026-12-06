import Foundation

public enum SymbolKind: Character, Sendable, Equatable {
    case dot = "."
    case dash = "-"

    public var flipped: SymbolKind { self == .dot ? .dash : .dot }
}

/// One dot or dash. Breaths near the cutoff are marked uncertain so the decoder can try the other reading.
public struct Symbol: Sendable, Equatable {
    public var kind: SymbolKind
    public var uncertain: Bool
    /// The measurement it was classified on, in seconds.
    public var measure: Double

    public init(kind: SymbolKind, uncertain: Bool = false, measure: Double = 0) {
        self.kind = kind
        self.uncertain = uncertain
        self.measure = measure
    }
}

/// Short breath = dot, long breath = dash.
public struct SymbolClassifier: Sendable {
    public enum Feature: String, Sendable, CaseIterable {
        /// Width at 50% of peak.
        case width
        /// 50% rising crossing to peak; ignores the exhale that dots and dashes share.
        case rise
        /// Start of the final rise (20% of peak) to peak; heart rate keeps climbing for as long as the inhale lasts.
        case climb
        /// The shorter of climb and 1.5 × rise (rise runs about 1.5× shorter than climb for dots and dashes alike).
        /// A slow heart-rate wave or a normal breath just before can stretch climb; rise, measured on the top half of
        /// the peak, isn't fooled.
        case inhale
    }

    public var feature: Feature
    /// Below the cutoff is a dot, at or above is a dash (seconds).
    public var cutoff: Double
    /// Measures inside this range are uncertain.
    public var uncertain: ClosedRange<Double>

    public init(feature: Feature, cutoff: Double, uncertain: ClosedRange<Double>) {
        self.feature = feature
        self.cutoff = cutoff
        self.uncertain = uncertain
    }

    /// Same cutoff, with the uncertain band scaled the way the plan's 2.5–4 s band sits around 3.5 s.
    public init(feature: Feature, cutoff: Double) {
        self.init(feature: feature, cutoff: cutoff, uncertain: (cutoff * 2.5 / 3.5)...(cutoff * 4.0 / 3.5))
    }

    /// For inhales timed directly (spacebar), from the plan: dot 1–2 s, dash 5–6 s, cutoff 3.5 s, uncertain 2.5–4 s.
    public static let timedInhale = SymbolClassifier(feature: .width, cutoff: 3.5, uncertain: 2.5...4.0)

    /// Default for breaths found in heart rate. On ~1,900 labelled synthetic breaths (noise 0.5–1.5, 2% missed beats)
    /// `inhale` misclassifies least: 3.2% at a 2.25 s cutoff, against 3.9% for climb, 4.8% for rise and 7.5% for width.
    /// The first real band recording retunes both (`breathtalk sweep` reports the separation).
    public static let heartRate = SymbolClassifier(feature: .inhale, cutoff: 2.25, uncertain: 1.9...2.7)

    /// For breaths found in the band's once-a-second heart rate, where every breath measures longer. With the band
    /// simulated as averaging over 2 s (`breathtalk sweep "HELLO" --signal hr`), `inhale` separates best (d′ 3.3):
    /// dots 2.1 s, dashes 3.8 s, cutoff 2.8 s; the uncertain band keeps the beat classifier's proportions. At 4 s of
    /// averaging dots and dashes barely separate (d′ 1.1), so the real band's averaging decides whether this works.
    public static let perSecondHeartRate = SymbolClassifier(feature: .inhale, cutoff: 2.8, uncertain: 2.35...3.35)

    public func classify(_ event: BreathEvent) -> Symbol {
        let value = event.measure(feature)
        return Symbol(kind: value < cutoff ? .dot : .dash, uncertain: uncertain.contains(value), measure: value)
    }
}
