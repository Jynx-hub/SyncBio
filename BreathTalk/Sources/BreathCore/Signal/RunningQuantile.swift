import Foundation

/// Quantile (median by default) of the most recent `capacity` values.
/// Keeps a sorted copy next to the ring buffer: O(n) per push, which is fine for n ≈ 300.
public struct RunningQuantile: Sendable {
    public let capacity: Int
    public let quantile: Double
    private var ring: [Double] = []
    private var head = 0
    private var sorted: [Double] = []

    public init(capacity: Int, quantile: Double = 0.5) {
        precondition(capacity > 0, "capacity must be positive")
        self.capacity = capacity
        self.quantile = quantile
        ring.reserveCapacity(capacity)
        sorted.reserveCapacity(capacity)
    }

    public var count: Int { sorted.count }

    public mutating func push(_ x: Double) {
        guard x.isFinite else { return }
        if ring.count < capacity {
            ring.append(x)
        } else {
            let oldest = ring[head]
            ring[head] = x
            head = (head + 1) % capacity
            sorted.remove(at: Self.lowerBound(of: oldest, in: sorted))
        }
        sorted.insert(x, at: Self.lowerBound(of: x, in: sorted))
    }

    public var value: Double? {
        sorted.isEmpty ? nil : RobustStats.quantileOfSorted(sorted, quantile)
    }

    /// First index whose element is not less than `x`.
    static func lowerBound(of x: Double, in a: [Double]) -> Int {
        var lo = 0, hi = a.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if a[mid] < x { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}
