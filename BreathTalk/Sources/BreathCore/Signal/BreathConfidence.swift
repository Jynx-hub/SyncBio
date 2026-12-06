import Foundation

/// How much to trust one detected breath, 0…1, from the beats around it: how much of the stretch the beats covered,
/// the longest gap between them, and how far the peak cleared the breath threshold. A breath read from a loose band
/// (half the beats missing, a 5 s hole in the middle, a peak just over the line) scores low; a clean one scores 1.
public enum BreathConfidence {
    /// Beats are judged from this long before the breath starts to its end.
    public static let leadSeconds = 5.0

    /// Coverage under 40% is 0 and from 90% counts fully; a gap of 2 s or less costs nothing and 8 s or more is 0; a
    /// peak right at the threshold takes a quarter off, twice it or more nothing. The beats decide; the peak only
    /// nudges, since clean simulated breaths peak 1.3–3× the threshold.
    public static func score(coverage: Double, longestGap: Double, margin: Double) -> Double {
        let covered = clamp01((coverage - 0.4) / 0.5)
        let gaps = clamp01(1 - (longestGap - 2) / 6)
        let clear = 0.75 + 0.25 * clamp01(margin - 1)
        return (covered * gaps * clear * 100).rounded() / 100
    }

    /// The score for `breath` given the beats recorded so far and the detector's threshold. Breaths timed directly
    /// (spacebar) are always 1.
    public static func score(_ breath: BreathEvent, coverage: BeatCoverage, sigma: Double?, threshold: Double?) -> Double {
        guard breath.origin == .detected else { return 1 }
        let from = breath.start - leadSeconds
        let margin = sigma.flatMap { sigma in threshold.map { breath.peak * sigma / $0 } } ?? 1
        return score(coverage: coverage.coverage(from: from, to: breath.end) ?? 0,
                     longestGap: coverage.longestGap(from: from, to: breath.end), margin: margin)
    }

    private static func clamp01(_ x: Double) -> Double { min(1, max(0, x)) }
}
