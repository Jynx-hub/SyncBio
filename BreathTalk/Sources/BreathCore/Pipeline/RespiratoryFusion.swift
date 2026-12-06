import Foundation

/// One breath signal from several PPG-derived respiratory modulations, each weighted by how well it is tracking now.
///
/// Breathing moves heart rate (the detector's usual input), but also each PPG pulse's size and the PPG's slow baseline.
/// The PPG keeps flowing when the band's beats drop out, so the other channels can carry a beat gap, and noise the
/// channels don't share averages away.
///
/// On a 10 Hz grid, every channel has its 30 s running median taken off, is turned to heart rate's sign and scaled to
/// heart rate's spread (σ_hr/σ_c, over the recent window), then they are averaged with weights and put back on heart
/// rate's level: `out = level_hr + Σ wᶜ·xᶜ / Σ wᶜ`. So the output is in bpm and the detector, its thresholds and its
/// classifiers keep their meaning; with heart rate alone the output is its input exactly.
///
/// Each weight is `prior × ramp × coverage² × quality`:
/// - ramp: 0→1 over `rampSeconds` after the channel comes back, so a returning channel can't step the output;
/// - coverage: the share of the last `windowSeconds` the channel had data (it fades during beat gaps);
/// - quality: for the PPG channels, how strongly their smoothed copy correlates with heart rate's over the window
///   (`|r|` over `minCorrelation`, which also sets the sign), times an SNR factor (breathing band over faster noise),
///   smoothed over `qualitySmoothingSeconds`. While heart rate is missing, correlation, sign and scale stay as they
///   were: that is what lets the PPG channels carry the gap. Heart rate's own quality is its SNR factor.
///
/// A grid point goes out once every live channel has reached it; a channel more than `staleSeconds` behind the newest
/// isn't waited for, so a dead channel never stalls the output.
public struct RespiratoryFusion: Sendable {
    public enum Channel: String, Sendable, CaseIterable {
        /// The detector's usual heart rate (beats, the band's `hr`, or PPG beats): the reference.
        case hr
        /// Heart rate from beats found in the raw PPG, when PPG beats aren't the reference already.
        case ppgRate = "ppg rate"
        /// How big each PPG pulse is.
        case pulse = "ppg pulse"
        /// The PPG's slow part.
        case baseline = "ppg baseline"

        /// Names for `BREATHTALK_FUSION_CHANNELS`.
        public var key: String {
            switch self {
            case .hr: "hr"
            case .ppgRate: "ppgrate"
            case .pulse: "pulse"
            case .baseline: "baseline"
            }
        }
    }

    public struct Config: Sendable, Equatable {
        public var rate = 10.0
        /// Long enough that chance correlation stays small: a 1 Hz pulse smoothed at 0.35 Hz has ~0.7 independent values a
        /// second, so 20 s gives chance |r| around 0.27, 40 s around 0.19.
        public var windowSeconds = 40.0
        public var baselineSeconds = 30.0
        /// The channels' smoothed copies, for the statistics only (the detector's own low-pass).
        public var statsLowPassHz = 0.35
        /// Heart rate and a PPG channel need this much overlap in the window before the channel counts.
        public var minOverlapSeconds = 20.0
        public var staleSeconds = 2.0
        public var minCorrelation = 0.3
        public var qualitySmoothingSeconds = 5.0
        /// After a gap longer than this a channel ramps back in over the same time, its running median started over.
        public var rampSeconds = 2.0
        public var pulseHoldSeconds = 3.0
        /// Starting weights, before coverage and quality. The PPG ones are guesses: on the band no PPG channel followed
        /// the breath well enough to set them (see `channels`).
        public var priors: [Channel: Double] = [.hr: 1, .ppgRate: 0.5, .pulse: 0.5, .baseline: 0.25]
        /// Heart rate alone by default, with PPG beats keeping the quality gate fresh through `bbi` gaps
        /// (`BreathPipeline`). Measured on the 2026-12-05 recordings, the PPG channels didn't earn their place:
        /// - pace runs 213302 and 214858: no PPG channel followed the breath (correlation with the cued lung volume
        ///   ppg beats +0.30/+0.23, pulse size −0.20/−0.25, baseline +0.01/−0.13; heart rate −0.08/+0.31), so they
        ///   earned about 2% of the fused signal there;
        /// - the accuracy recording (20 prompted trials): heart rate alone read 3 correct, adding any PPG channel 0–1,
        ///   and every PPG channel added false breaths across the day's sessions (204–312 breaths against 124).
        /// `BREATHTALK_FUSION_CHANNELS` turns them on to measure again on a better-fitting band.
        public var channels: Set<Channel> = [.hr]

        public init() {}

        /// Every channel on, for measuring (`pace-report`, `BREATHTALK_FUSION_CHANNELS=all`).
        public static var allChannels: Config {
            var config = Config()
            config.channels = Set(Channel.allCases)
            return config
        }
    }

    public struct ParseError: Error, CustomStringConvertible, Equatable {
        public let description: String
    }

    public struct Summary: Sendable, Equatable {
        /// Points sent out.
        public var points = 0
        /// Of those, points heart rate wasn't present for (carried by the PPG channels).
        public var withoutHR = 0
        /// Each channel's summed share of the output (its weight over the total, per point).
        public var share: [Channel: Double] = [:]
        /// Summed seconds each point waited for slower channels.
        public var lagSeconds = 0.0
        /// Points that came in behind what had gone out already (as after the source changes), dropped.
        public var late = 0

        public func meanShare(_ channel: Channel) -> Double { points > 0 ? (share[channel] ?? 0) / Double(points) : 0 }
        public var meanLag: Double { points > 0 ? lagSeconds / Double(points) : 0 }
    }

    public let config: Config
    private var channels: [Channel: RespiratoryChannel] = [:]
    private var next: Int?
    private var ready: [(time: Double, bpm: Double)] = []
    private var hrLevel: Double?
    /// Each channel's weight at the latest point.
    public private(set) var weights: [Channel: Double] = [:]
    public private(set) var summary = Summary()

    public init(config: Config = Config()) {
        self.config = config
        let rate = config.rate
        for channel in Channel.allCases where channel == .hr || config.channels.contains(channel) {
            let fill: RespiratoryChannel.Fill = switch channel {
            case .hr, .ppgRate: .exact
            case .pulse: .held(Int(config.pulseHoldSeconds * rate))
            // The baseline comes at 12.5 Hz: each point holds until the next.
            case .baseline: .held(3)
            }
            channels[channel] = RespiratoryChannel(fill: fill, rate: rate, windowSeconds: config.windowSeconds,
                                                   baselineSeconds: config.baselineSeconds, lowPassHz: config.statsLowPassHz,
                                                   restartSeconds: config.rampSeconds,
                                                   quality: channel == .hr ? 1 : 0)
        }
    }

    /// Whether `channel` is in use.
    public func uses(_ channel: Channel) -> Bool { channels[channel] != nil }

    /// One point of `channel`. Points of a channel come in time order.
    public mutating func push(_ channel: Channel, time: Double, value: Double) {
        guard channels[channel] != nil else { return }
        if next == nil { next = Int((time * config.rate).rounded(.up)) }
        if channels[channel]?.push(time: time, value: value, notBefore: next) == false { summary.late += 1 }
        release()
    }

    /// Fused points ready to go to the detector.
    public mutating func drain() -> [(time: Double, bpm: Double)] {
        defer { ready.removeAll() }
        return ready
    }

    private mutating func release() {
        // Nothing can go out before heart rate's level is known, and going early would leave it behind.
        guard var i = next, channels[.hr]?.watermark != nil else { return }
        let marks = channels.values.compactMap(\.watermark)
        guard let newest = marks.max() else { return }
        let stale = Int(config.staleSeconds * config.rate)
        let live = marks.filter { $0 >= newest - stale }
        while i <= newest, live.allSatisfy({ $0 >= i }) {
            emit(i, lag: Double(newest - i) / config.rate)
            i += 1
        }
        next = i
    }

    private mutating func emit(_ i: Int, lag: Double) {
        for key in Channel.allCases { channels[key]?.process(i) }
        let reference = channels[.hr]?.smoothed
        let minPairs = config.minOverlapSeconds * config.rate
        let alpha = 1 / (config.qualitySmoothingSeconds * config.rate)
        let rampIndices = max(1, config.rampSeconds * config.rate)
        var weights: [Channel: Double] = [:]
        var mix: [Channel: Double] = [:]
        for key in Channel.allCases {
            guard var channel = channels[key] else { continue }
            channel.record(reference: key == .hr ? nil : reference)
            // Statistics move only while heart rate is here to compare against; otherwise they stay as they were.
            if reference != nil {
                var target: Double?
                if key == .hr {
                    target = channel.snrFactor
                } else if channel.learn(minPairs: minPairs) {
                    let consistency = max(0, min(1, (abs(channel.correlation) - config.minCorrelation) / (1 - config.minCorrelation)))
                    target = consistency * channel.snrFactor
                }
                if let target { channel.quality += alpha * (target - channel.quality) }
            }
            if let d = channel.detrended {
                let ramp = min(1, Double(channel.run) / rampIndices)
                let w = (config.priors[key] ?? 0) * ramp * channel.coverage * channel.coverage * channel.quality
                if w > 0 {
                    weights[key] = w
                    mix[key] = key == .hr ? d : (channel.correlation < 0 ? -1 : 1) * channel.scale * d
                }
            }
            channels[key] = channel
        }
        if let level = channels[.hr]?.level, channels[.hr]?.detrended != nil { hrLevel = level }
        self.weights = weights
        let time = Double(i) / config.rate
        let total = Channel.allCases.reduce(0) { $0 + (weights[$1] ?? 0) }
        let hrPresent = channels[.hr]?.detrended != nil
        let value: Double
        if weights.keys.allSatisfy({ $0 == .hr }), let raw = channels[.hr]?.value {
            // Heart rate alone: its own value, exactly.
            value = raw
            summary.share[.hr, default: 0] += 1
        } else if total > 0, let level = hrLevel {
            value = level + Channel.allCases.reduce(0) { $0 + (weights[$1] ?? 0) * (mix[$1] ?? 0) } / total
            for (key, w) in weights { summary.share[key, default: 0] += w / total }
        } else {
            return
        }
        summary.points += 1
        if !hrPresent { summary.withoutHR += 1 }
        summary.lagSeconds += lag
        ready.append((time, value))
    }
}

extension RespiratoryFusion {
    /// A channel's learnt state, for tests and the summary.
    struct ChannelState {
        var correlation: Double
        var scale: Double
        var quality: Double
    }

    func channel(_ channel: Channel) -> ChannelState? {
        channels[channel].map { ChannelState(correlation: $0.correlation, scale: $0.scale, quality: $0.quality) }
    }
}

extension RespiratoryFusion.Config {
    /// Stands in for `--signal` when the flag isn't given, so a script that can't pass flags can still try the fused
    /// signal: `BREATHTALK_SIGNAL=fused python3 .bt-replay-metric.py …`.
    public static let signalVariable = "BREATHTALK_SIGNAL"
    /// Which PPG channels join heart rate: a list of ppgrate, pulse, baseline, or all (hr is always in). Off by default;
    /// for measuring.
    public static let channelsVariable = "BREATHTALK_FUSION_CHANNELS"

    /// The detector's source and fusion from `--signal` (or `BREATHTALK_SIGNAL`): auto, bbi, hr, ppg, or fused, which
    /// is auto's source choice with the fused signal on top.
    public static func parse(signal flag: String?, environment: [String: String]) throws -> (signal: SignalMode, fusion: Self?) {
        let name = flag ?? environment[signalVariable].flatMap { $0.isEmpty ? nil : $0 }
        guard let name, name != "auto" else { return (.auto, nil) }
        if let signal = HeartSignal(rawValue: name) { return (.fixed(signal), nil) }
        guard name == "fused" else {
            let source = flag != nil ? "--signal" : signalVariable
            throw RespiratoryFusion.ParseError(description: "\(source) is auto, bbi, hr, ppg or fused")
        }
        var config = Self()
        if let list = environment[channelsVariable], !list.isEmpty {
            var names = list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            if names == ["all"] { names = RespiratoryFusion.Channel.allCases.map(\.key) }
            let chosen = names.map { name in RespiratoryFusion.Channel.allCases.first { $0.key == name } }
            guard !chosen.isEmpty, chosen.allSatisfy({ $0 != nil }) else {
                throw RespiratoryFusion.ParseError(description: "\(channelsVariable) is all, or a list of hr, ppgrate, pulse, baseline")
            }
            config.channels = Set(chosen.compactMap { $0 }).union([.hr])
        }
        return (.auto, config)
    }
}

extension RespiratoryFusion.Summary: CustomStringConvertible {
    /// One line for the end of a replay or sim.
    public var description: String {
        let shares = RespiratoryFusion.Channel.allCases.filter { share[$0] != nil }
            .map { String(format: "%@ %.2f", $0.rawValue, meanShare($0)) }.joined(separator: " · ")
        let absent = points > 0 ? 100 * Double(withoutHR) / Double(points) : 0
        return String(format: "fusion: %@ (mean share of %d points); hr absent on %.0f%% of them, carried by ppg; "
                      + "%.1f s mean wait for slower channels; %d late points dropped", shares, points, absent, meanLag, late)
    }
}
