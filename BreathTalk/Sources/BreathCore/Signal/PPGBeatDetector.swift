import Foundation

/// Finds heartbeats in the band's raw PPG on the Mac, for when the band's own beats (`bbi`) don't arrive.
///
/// Causal, on a 12.5 Hz grid (the band's 80 ms PPG): resample, band-pass 0.7–3.5 Hz (42–210 bpm), then a peak above
/// half of a slowly decaying recent maximum, at least `refractory` after the last, timed to a fraction of a sample by
/// a parabola through the top three points. Intervals between consecutive peaks become beats.
///
/// Any gap longer than `maxGap` is a break: everything restarts and no interval spans it. Each stretch starts with a
/// warm-up whose samples neither make peaks nor set the threshold (the band's PPG opens with a large filter transient).
/// Whether a pulse is a peak or a trough on this band isn't documented, so by default both are tracked and the one
/// with the steadier intervals wins.
public struct PPGBeatDetector: Sendable {
    public enum Polarity: String, Sendable {
        case auto, normal, inverted
    }

    public struct Config: Sendable {
        public var sampleRate = 12.5
        public var highPassHz = 0.7
        public var lowPassHz = 3.5
        /// Longer than this between samples is a break.
        public var maxGap = 1.0
        public var warmUpSeconds = 2.0
        /// No two beats closer than this (200 bpm).
        public var refractory = 0.3
        /// A peak must reach this fraction of the recent maximum.
        public var thresholdRatio = 0.5
        /// Time constant of the recent maximum's decay.
        public var decaySeconds = 2.0
        public var minMs = 300.0
        public var maxMs = 2000.0
        public var polarity = Polarity.auto
        /// With `.auto`, the choice is made once both polarities have this many intervals.
        public var polarityIntervals = 10

        public init() {}
    }

    public struct Beat: Sendable, Equatable {
        /// When the beat's peak was.
        public var time: Double
        /// Interval since the peak before it.
        public var ms: Double
        /// The pulse's size: its peak over the lowest point since the peak before, in the filtered PPG's units.
        public var amplitude: Double
    }

    public let config: Config
    /// The polarity in use; nil while `.auto` is still deciding.
    public private(set) var polarity: Polarity?
    /// Beats reported.
    public private(set) var beatCount = 0
    /// Unbroken stretches of PPG seen.
    public private(set) var segments = 0
    /// Seconds covered by those stretches, the open one included.
    public var coveredSeconds: Double {
        closedSeconds + (last.flatMap { last in segmentStart.map { last.time - $0 } } ?? 0)
    }
    /// Seconds from the first PPG sample to the latest.
    public var spanSeconds: Double {
        guard let first = firstTime, let last else { return 0 }
        return last.time - first
    }

    private var last: (time: Double, value: Double)?
    private var firstTime: Double?
    private var closedSeconds = 0.0
    private var segmentStart: Double?
    private var nextIndex = 0
    private var highPass: Biquad
    private var lowPass: Biquad
    private var primed = false
    private var normal = PeakTracker()
    private var inverted = PeakTracker()

    public init(config: Config = Config()) {
        self.config = config
        highPass = .highPass(cutoff: config.highPassHz, sampleRate: config.sampleRate)
        lowPass = .lowPass(cutoff: config.lowPassHz, sampleRate: config.sampleRate)
        polarity = config.polarity == .auto ? nil : config.polarity
    }

    /// Feeds one PPG sample (seconds, raw value). Returns beats whose peak just became certain.
    public mutating func push(time: Double, value: Double) -> [Beat] {
        guard value.isFinite else { return [] }
        guard let prev = last else {
            startSegment(at: time, value: value)
            return []
        }
        if time <= prev.time { return [] }
        if time - prev.time > config.maxGap {
            endSegment(at: prev.time)
            startSegment(at: time, value: value)
            return []
        }
        last = (time, value)
        var beats: [Beat] = []
        while Double(nextIndex) / config.sampleRate <= time {
            let t = Double(nextIndex) / config.sampleRate
            let f = (t - prev.time) / (time - prev.time)
            beats += process(time: t, raw: prev.value + f * (value - prev.value))
            nextIndex += 1
        }
        return beats
    }

    private mutating func startSegment(at time: Double, value: Double) {
        if firstTime == nil { firstTime = time }
        last = (time, value)
        segmentStart = time
        segments += 1
        nextIndex = Int((time * config.sampleRate).rounded(.up))
        primed = false
        normal.reset()
        inverted.reset()
    }

    private mutating func endSegment(at time: Double) {
        if let start = segmentStart { closedSeconds += time - start }
        segmentStart = nil
    }

    private mutating func process(time: Double, raw: Double) -> [Beat] {
        if !primed {
            highPass.prime(raw)
            lowPass.prime(0)
            primed = true
        }
        let y = lowPass.process(highPass.process(raw))
        let warm = time - (segmentStart ?? time) >= config.warmUpSeconds
        let dt = 1 / config.sampleRate
        let up = normal.push(time: time, value: y, warm: warm, dt: dt, config: config)
        let down = inverted.push(time: time, value: -y, warm: warm, dt: dt, config: config)
        if polarity == nil {
            let n = config.polarityIntervals
            if normal.recent.count >= n, inverted.recent.count >= n {
                polarity = normal.variation <= inverted.variation ? .normal : .inverted
            }
            return []
        }
        let beats = polarity == .inverted ? down : up
        beatCount += beats.count
        return beats
    }
}

/// Peaks in one polarity of the filtered PPG.
private struct PeakTracker: Sendable {
    private var window: [(time: Double, value: Double)] = []
    private var recentMax = 0.0
    private var lastPeak: Double?
    /// The lowest value since the last peak, for the next pulse's size.
    private var trough = Double.infinity
    /// The latest intervals (ms), to judge how steady this polarity is.
    private(set) var recent: [Double] = []

    /// Coefficient of variation of the recent intervals.
    var variation: Double {
        guard let mean = RobustStats.mean(recent), mean > 0, let sd = RobustStats.standardDeviation(recent) else { return .infinity }
        return sd / mean
    }

    mutating func reset() {
        window = []
        recentMax = 0
        lastPeak = nil
        trough = .infinity
    }

    mutating func push(time: Double, value: Double, warm: Bool, dt: Double, config: PPGBeatDetector.Config) -> [PPGBeatDetector.Beat] {
        window.append((time, value))
        if window.count > 3 { window.removeFirst(window.count - 3) }
        guard warm else { return [] }
        recentMax = max(value, recentMax * exp(-dt / config.decaySeconds))
        guard window.count == 3 else { return [] }
        let (a, b, c) = (window[0], window[1], window[2])
        trough = min(trough, a.value)
        guard b.value > a.value, b.value >= c.value, b.value > 0, b.value >= config.thresholdRatio * recentMax else { return [] }
        // Parabola through the three points: the vertex is the peak's time.
        let curvature = a.value - 2 * b.value + c.value
        let offset = curvature < 0 ? 0.5 * (a.value - c.value) / curvature : 0
        let peak = b.time + max(-0.5, min(0.5, offset)) * dt
        if let previous = lastPeak, peak - previous < config.refractory { return [] }
        let amplitude = b.value - trough
        trough = .infinity
        defer { lastPeak = peak }
        guard let previous = lastPeak else { return [] }
        let ms = (peak - previous) * 1000
        guard (config.minMs...config.maxMs).contains(ms) else { return [] }
        recent.append(ms)
        if recent.count > 20 { recent.removeFirst(recent.count - 20) }
        return [PPGBeatDetector.Beat(time: peak, ms: ms, amplitude: amplitude)]
    }
}
