import Foundation

/// How much of recent time the heart samples actually cover. A beat interval covers the stretch it measured (`t − ms`
/// to `t`); a once-a-second heart-rate reading covers the second before it. A loose band drops beats, and what's left
/// of the signal is a few islands with gaps between: on the band of 2026-12-05 coverage ran 14–84%.
public struct BeatCoverage: Sendable {
    /// Spans older than this are forgotten.
    public var keepSeconds = 60.0
    /// Covered stretches, sorted and merged.
    public private(set) var spans: [(start: Double, end: Double)] = []
    /// Where the first span recorded since the last reset began.
    public private(set) var firstTime: Double?

    public init() {}

    /// The end of the newest covered stretch.
    public var lastTime: Double? { spans.last?.end }

    public mutating func record(time: Double, covering seconds: Double) {
        let span = (start: time - max(0, seconds), end: time)
        firstTime = min(firstTime ?? span.start, span.start)
        // Beats arrive in order, so this almost always extends or follows the last span.
        var i = spans.count
        while i > 0, spans[i - 1].start > span.start { i -= 1 }
        spans.insert(span, at: i)
        var j = max(0, i - 1)
        while j + 1 < spans.count {
            if spans[j + 1].start <= spans[j].end {
                spans[j].end = max(spans[j].end, spans[j + 1].end)
                spans.remove(at: j + 1)
            } else if j >= i {
                break
            } else {
                j += 1
            }
        }
        let cut = time - keepSeconds
        if let drop = spans.firstIndex(where: { $0.end >= cut }), drop > 0 { spans.removeFirst(drop) }
    }

    /// The fraction of `from…to` covered, or nil for an empty stretch.
    public func coverage(from: Double, to: Double) -> Double? {
        guard to > from else { return nil }
        var covered = 0.0
        for span in spans where span.end > from && span.start < to {
            covered += min(span.end, to) - max(span.start, from)
        }
        return min(1, covered / (to - from))
    }

    /// The longest uncovered stretch inside `from…to` (seconds), counting the edges.
    public func longestGap(from: Double, to: Double) -> Double {
        guard to > from else { return 0 }
        var longest = 0.0
        var cursor = from
        for span in spans where span.end > from && span.start < to {
            longest = max(longest, span.start - cursor)
            cursor = max(cursor, span.end)
        }
        return max(longest, to - cursor)
    }

    public mutating func reset() {
        spans = []
        firstTime = nil
    }
}
