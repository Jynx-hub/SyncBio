import Foundation

/// A signal on an even time grid: `values[i]` is at `start + i / rate`, nil where there was no data.
public struct GridSeries: Sendable, Equatable {
    public var start: Double
    public var rate: Double
    public var values: [Double?]

    public init(start: Double, rate: Double, values: [Double?]) {
        self.start = start
        self.rate = rate
        self.values = values
    }

    public func time(_ index: Int) -> Double { start + Double(index) / rate }

    /// The value at the grid point nearest `t`.
    public func value(at t: Double) -> Double? {
        let index = Int(((t - start) * rate).rounded())
        return values.indices.contains(index) ? values[index] : nil
    }

    /// Fraction of the grid points from `from` to `to` that have data.
    public func coverage(from: Double, to: Double) -> Double {
        let first = max(0, Int(((from - start) * rate).rounded(.up)))
        let last = min(values.count - 1, Int(((to - start) * rate).rounded(.down)))
        guard last >= first else { return 0 }
        return Double(values[first...last].count { $0 != nil }) / Double(last - first + 1)
    }
}

/// The band signals that might follow breathing closely enough to steer by, each made from recorded samples and put on
/// one 10 Hz grid, so a paced run can score them side by side (`PaceFit`).
///
/// Every signal gets the same last steps (`condition`): its 30 s running median is taken off (heart rate and the PPG
/// drift over minutes) and a 0.5 Hz low-pass smooths it. Both are causal, as a live ball would need. `PaceFit` puts the
/// cues through the same steps before comparing.
public enum BreathSignals {
    public enum Kind: String, Sendable, CaseIterable {
        /// Heart rate from the band's beat intervals (`bbi`).
        case beats
        /// Heart rate from beats found in the raw PPG.
        case ppgBeats = "ppg beats"
        /// The band's once-a-second heart rate (`hr`).
        case hr
        /// The PPG's slow part (under 0.5 Hz): blood volume under the sensor shifts with the pressure in the chest.
        case ppgBaseline = "ppg baseline"
        /// How big each PPG pulse is, which breathing also modulates.
        case ppgPulse = "ppg pulse size"
    }

    public static let rate = 10.0
    static let baselineSeconds = 30.0
    static let smoothingHz = 0.5

    /// Each signal from `from` to `to`, in `Kind` order.
    public static func make(_ samples: [SensorSample], from: Double, to: Double) -> [(kind: Kind, series: GridSeries)] {
        let sorted = samples.sorted { $0.time < $1.time }
        return Kind.allCases.map { kind in
            let (points, maxGap) = points(kind, sorted)
            return (kind, condition(grid(points, from: from, to: to, maxGap: maxGap)))
        }
    }

    /// The signal's raw points, and the longest gap between two of them that may be bridged.
    static func points(_ kind: Kind, _ samples: [SensorSample]) -> ([(time: Double, value: Double)], Double) {
        switch kind {
        case .beats:
            var cleaner = BBICleaner()
            var resampler = BeatResampler(rate: rate)
            var out: [(time: Double, value: Double)] = []
            for case .bbi(let time, let ms) in samples {
                for beat in cleaner.clean(time: time, ms: ms) {
                    out += resampler.push(time: beat.time, ms: beat.ms).map { ($0.time, $0.bpm) }
                }
            }
            return (out, 0.15)
        case .ppgBeats:
            var detector = PPGBeatDetector()
            var cleaner = BBICleaner()
            var resampler = BeatResampler(rate: rate)
            var out: [(time: Double, value: Double)] = []
            for case .ppg(let time, let value) in samples {
                for found in detector.push(time: time, value: value) {
                    for beat in cleaner.clean(time: found.time, ms: found.ms) {
                        out += resampler.push(time: beat.time, ms: beat.ms).map { ($0.time, $0.bpm) }
                    }
                }
            }
            return (out, 0.15)
        case .hr:
            var cleaner = HRCleaner()
            var resampler = BeatResampler(rate: rate)
            var out: [(time: Double, value: Double)] = []
            for case .hr(let time, let bpm) in samples {
                guard let bpm = cleaner.clean(bpm: bpm) else { continue }
                out += resampler.push(time: time, bpm: bpm).map { ($0.time, $0.bpm) }
            }
            return (out, 0.15)
        case .ppgBaseline:
            return (baseline(samples), 0.2)
        case .ppgPulse:
            var detector = PPGBeatDetector()
            var out: [(time: Double, value: Double)] = []
            for case .ppg(let time, let value) in samples {
                out += detector.push(time: time, value: value).map { ($0.time, $0.amplitude) }
            }
            return (out, 3)
        }
    }

    /// The PPG's slow part on its own 12.5 Hz grid: low-passed at 0.5 Hz, restarted (with a 2 s warm-up) after any gap
    /// over 1 s, since the band's PPG opens each stretch with a filter transient. No high-pass: it would drain a held
    /// breath away, and the running median in `condition` already takes the drift off.
    static func baseline(_ samples: [SensorSample]) -> [(time: Double, value: Double)] {
        let rate = PPGBeatDetector.Config().sampleRate
        var out: [(time: Double, value: Double)] = []
        var last: (time: Double, value: Double)?
        var stretchStart = 0.0
        var nextIndex = 0
        var lowPass = Biquad.lowPass(cutoff: smoothingHz, sampleRate: rate)
        var primed = false
        for case .ppg(let time, let value) in samples where value.isFinite {
            guard let prev = last, time - prev.time <= 1 else {
                last = (time, value)
                stretchStart = time
                nextIndex = Int((time * rate).rounded(.up))
                primed = false
                continue
            }
            guard time > prev.time else { continue }
            last = (time, value)
            while Double(nextIndex) / rate <= time {
                let t = Double(nextIndex) / rate
                let raw = prev.value + (t - prev.time) / (time - prev.time) * (value - prev.value)
                nextIndex += 1
                if !primed {
                    lowPass.prime(raw)
                    primed = true
                }
                let y = lowPass.process(raw)
                if t - stretchStart >= 2 { out.append((t, y)) }
            }
        }
        return out
    }

    /// Points onto the grid from `from` to `to`, interpolated between neighbours no more than `maxGap` apart.
    static func grid(_ points: [(time: Double, value: Double)], from: Double, to: Double, maxGap: Double) -> GridSeries {
        let count = max(0, Int(((to - from) * rate).rounded(.down)) + 1)
        var values = [Double?](repeating: nil, count: count)
        var j = 0
        for i in 0..<count {
            let t = from + Double(i) / rate
            while j + 1 < points.count, points[j + 1].time <= t { j += 1 }
            guard j < points.count, points[j].time <= t else { continue }
            if points[j].time == t {
                values[i] = points[j].value
            } else if j + 1 < points.count, points[j + 1].time - points[j].time <= maxGap {
                let a = points[j], b = points[j + 1]
                values[i] = a.value + (t - a.time) / (b.time - a.time) * (b.value - a.value)
            }
        }
        return GridSeries(start: from, rate: rate, values: values)
    }

    /// Takes off the running median and smooths, both causal. The low-pass restarts after a gap.
    static func condition(_ series: GridSeries) -> GridSeries {
        var median = RunningQuantile(capacity: Int(baselineSeconds * rate))
        var lowPass = Biquad.lowPass(cutoff: smoothingHz, sampleRate: rate)
        var primed = false
        var out = series
        for (i, value) in series.values.enumerated() {
            guard let value else {
                primed = false
                continue
            }
            median.push(value)
            let detrended = value - (median.value ?? value)
            if !primed {
                lowPass.prime(detrended)
                primed = true
            }
            out.values[i] = lowPass.process(detrended)
        }
        return out
    }
}
