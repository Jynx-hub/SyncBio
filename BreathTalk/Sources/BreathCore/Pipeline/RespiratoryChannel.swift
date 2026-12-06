import Foundation

/// One input of `RespiratoryFusion`: its raw points by grid index, the trend taken off, and running statistics over a
/// recent window that say how well it follows the breath right now.
struct RespiratoryChannel: Sendable {
    enum Fill: Sendable {
        /// Points land on grid indices already (resampled heart rate); a missing index is a gap.
        case exact
        /// Each point holds from its index on, for at most this many indices (a pulse's size until the next pulse).
        case held(Int)
    }

    struct Window: Sendable {
        var n = 0.0, s = 0.0, ss = 0.0, sr = 0.0, srr = 0.0
        var pairs = 0.0, px = 0.0, py = 0.0, pxx = 0.0, pyy = 0.0, pxy = 0.0
    }

    /// What one grid index left in the window, so it can be taken out again.
    private struct Entry: Sendable {
        var smoothed: Double
        var residual: Double
        var reference: Double?
    }

    let fill: Fill
    private let capacity: Int
    private let lowPassHz: Double
    private let rate: Double
    private let restartGap: Int
    private var exact: [Int: Double] = [:]
    private var held: [(index: Int, value: Double)] = []
    /// The newest grid index this channel has a say about.
    private(set) var watermark: Int?

    private var median: RunningQuantile
    private var lowPass: Biquad
    private var lastPresent: Int?
    /// The 30 s running median: the channel's level.
    private(set) var level: Double?
    /// At the index processed last: the value with its median taken off, and that low-passed. Nil where absent.
    private(set) var detrended: Double?
    private(set) var smoothed: Double?
    /// The raw value at the index processed last.
    private(set) var value: Double?

    private var ring: [Entry?]
    private var head = 0
    private var seen = 0
    private(set) var sums = Window()
    /// Consecutive present indices, for the ramp back in after a gap.
    private(set) var run = 0

    // Learnt against the reference (heart rate); frozen while it is missing.
    private(set) var correlation = 0.0
    private(set) var scale = 1.0
    /// Smoothed consistency × SNR factor, 0…1.
    var quality: Double

    init(fill: Fill, rate: Double, windowSeconds: Double, baselineSeconds: Double, lowPassHz: Double, restartSeconds: Double,
         quality: Double) {
        self.fill = fill
        restartGap = max(1, Int(restartSeconds * rate))
        self.rate = rate
        self.lowPassHz = lowPassHz
        self.quality = quality
        capacity = max(1, Int(windowSeconds * rate))
        ring = Array(repeating: nil, count: capacity)
        median = RunningQuantile(capacity: max(1, Int(baselineSeconds * rate)))
        lowPass = .lowPass(cutoff: lowPassHz, sampleRate: rate)
    }

    /// Returns false for a point that came too late to use.
    @discardableResult
    mutating func push(time: Double, value: Double, notBefore next: Int?) -> Bool {
        guard value.isFinite else { return true }
        switch fill {
        case .exact:
            let index = Int((time * rate).rounded())
            // A point behind what already went out is lost, but it still marks the channel as live, so the output
            // waits for it from now on instead of running ahead of it for good.
            watermark = max(watermark ?? index, index)
            if let next, index < next { return false }
            exact[index] = value
        case .held:
            let index = Int((time * rate - 1e-9).rounded(.up))
            if let last = held.last, index <= last.index {
                if index == last.index { held[held.count - 1].value = value }
                return true
            }
            held.append((index, value))
            watermark = index
        }
        return true
    }

    /// The raw value at grid index `i`; later calls must not go back.
    private mutating func take(_ i: Int) -> Double? {
        switch fill {
        case .exact:
            return exact.removeValue(forKey: i)
        case .held(let hold):
            while held.count > 1, held[1].index <= i { held.removeFirst() }
            guard let point = held.first, point.index <= i, i - point.index <= hold else { return nil }
            return point.value
        }
    }

    /// Processes grid index `i`: detrend and smooth this channel's value, if it has one.
    mutating func process(_ i: Int) {
        value = take(i)
        guard let value else {
            detrended = nil
            smoothed = nil
            run = 0
            return
        }
        // Back after a real gap: the level may have moved (the band's PPG restarts with a new offset), so the median
        // starts over instead of reading the new level as a huge swing.
        if let last = lastPresent, i - last > restartGap {
            median = RunningQuantile(capacity: median.capacity)
        }
        median.push(value)
        let level = median.value ?? value
        self.level = level
        let d = value - level
        if lastPresent != i - 1 {
            lowPass = .lowPass(cutoff: lowPassHz, sampleRate: rate)
            lowPass.prime(d)
        }
        lastPresent = i
        detrended = d
        smoothed = lowPass.process(d)
        run += 1
    }

    /// Adds index `i` (already processed) to the window, paired with the reference's smoothed value there.
    mutating func record(reference: Double?) {
        if let old = ring[head] { remove(old) }
        let entry = smoothed.map { Entry(smoothed: $0, residual: (detrended ?? $0) - $0, reference: reference) }
        ring[head] = entry
        if let entry { add(entry) }
        head = (head + 1) % capacity
        seen = min(seen + 1, capacity)
    }

    private mutating func add(_ e: Entry) { apply(e, sign: 1) }
    private mutating func remove(_ e: Entry) { apply(e, sign: -1) }

    private mutating func apply(_ e: Entry, sign: Double) {
        sums.n += sign
        sums.s += sign * e.smoothed
        sums.ss += sign * e.smoothed * e.smoothed
        sums.sr += sign * e.residual
        sums.srr += sign * e.residual * e.residual
        if let y = e.reference {
            sums.pairs += sign
            sums.px += sign * e.smoothed
            sums.py += sign * y
            sums.pxx += sign * e.smoothed * e.smoothed
            sums.pyy += sign * y * y
            sums.pxy += sign * e.smoothed * y
        }
    }

    /// Share of the window's indices that had a value.
    var coverage: Double { seen > 0 ? max(0, sums.n) / Double(seen) : 0 }

    /// Breathing band over faster noise, as s/(1+s): 0 for noise, near 1 for a clean slow signal.
    var snrFactor: Double {
        guard sums.n >= 2 else { return 0 }
        let signal = max(0, sums.ss / sums.n - pow(sums.s / sums.n, 2))
        let noise = max(0, sums.srr / sums.n - pow(sums.sr / sums.n, 2))
        guard noise > 0 else { return signal > 0 ? 1 : 0 }
        let s = signal / noise
        return s / (1 + s)
    }

    /// Updates correlation and scale against the reference, given enough overlap. Returns false when it couldn't.
    mutating func learn(minPairs: Double) -> Bool {
        guard sums.pairs >= minPairs else { return false }
        let n = sums.pairs
        let vx = sums.pxx / n - pow(sums.px / n, 2)
        let vy = sums.pyy / n - pow(sums.py / n, 2)
        guard vx > 1e-12, vy > 1e-12 else { return false }
        let cov = sums.pxy / n - sums.px / n * sums.py / n
        correlation = max(-1, min(1, cov / (vx * vy).squareRoot()))
        scale = (vy / vx).squareRoot()
        return true
    }
}
