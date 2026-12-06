import Foundation

public enum RobustStats {
    public static func median(_ xs: [Double]) -> Double? {
        quantile(xs, 0.5)
    }

    public static func quantile(_ xs: [Double], _ q: Double) -> Double? {
        guard !xs.isEmpty else { return nil }
        return quantileOfSorted(xs.sorted(), q)
    }

    /// Linear-interpolated quantile of an already sorted, non-empty array.
    public static func quantileOfSorted(_ sorted: [Double], _ q: Double) -> Double {
        let pos = min(max(q, 0), 1) * Double(sorted.count - 1)
        let lo = Int(pos.rounded(.down))
        let hi = Int(pos.rounded(.up))
        return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - Double(lo))
    }

    /// Median absolute deviation from the median.
    public static func mad(_ xs: [Double]) -> Double? {
        guard let m = median(xs) else { return nil }
        return median(xs.map { abs($0 - m) })
    }

    /// MAD scaled by 1.4826, which estimates σ for Gaussian data and ignores outliers.
    public static func robustSigma(_ xs: [Double]) -> Double? {
        mad(xs).map { 1.4826 * $0 }
    }

    public static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    public static func standardDeviation(_ xs: [Double]) -> Double? {
        guard xs.count > 1, let m = mean(xs) else { return nil }
        return (xs.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(xs.count - 1)).squareRoot()
    }
}
