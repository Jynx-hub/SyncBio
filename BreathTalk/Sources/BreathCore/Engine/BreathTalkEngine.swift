import Foundation

/// What the engine reports for each source event, in order.
public enum EngineOutput: Sendable, Equatable {
    case symbol(Symbol, BreathEvent)
    case decoded(DecoderOutput)
    case effect(Effect)
    /// The detector switched to a different heart-rate source.
    case signalChanged(HeartSignal)
}

/// The whole speaking model: samples or breaths in, dots and dashes, letters, words and speech out.
/// The same engine runs on synthetic heartbeats, replays, the spacebar, and (phase 2) the live band.
public final class BreathTalkEngine {
    public struct Config: Sendable {
        public var detector = BreathEventDetector.Config()
        public var cleaner = BBICleaner.Config()
        /// Which heart-rate source feeds the detector.
        public var signal = SignalMode.auto
        public var decoder = MorseDecoder.Config.heartRate
        /// Letter and word gaps while the band's once-a-second heart rate is the source.
        public var perSecondHRDecoder = MorseDecoder.Config.perSecondHeartRate
        /// For breaths found in heart rate.
        public var heartRateClassifier = SymbolClassifier.heartRate
        /// For breaths found in the band's once-a-second heart rate, which the band smooths, so its breaths measure
        /// longer. Tuned with `breathtalk sweep --signal hr`.
        public var perSecondHRClassifier = SymbolClassifier.perSecondHeartRate
        /// For breaths timed directly (spacebar).
        public var timedClassifier = SymbolClassifier.timedInhale

        public init() {}

        /// For sources that time each inhale themselves (spacebar): no detection lag, so shorter gaps.
        public static var directInput: Config {
            var config = Config()
            config.decoder = .direct
            return config
        }
    }

    public let config: Config
    public private(set) var pipeline: BreathPipeline
    public private(set) var decoder: MorseDecoder
    public let composer: Composer
    /// Latest time seen on the source's clock.
    public private(set) var now = 0.0
    /// When the current direct inhale started (key held), if one is in progress.
    public private(set) var inhaleStartedAt: Double?

    public init(config: Config = Config(), composer: Composer = Composer()) {
        self.config = config
        self.composer = composer
        pipeline = BreathPipeline(detector: config.detector, cleaner: config.cleaner, signal: config.signal)
        decoder = MorseDecoder(config: config.signal == .fixed(.hr) ? config.perSecondHRDecoder : config.decoder)
    }

    public var isPending: Bool { pipeline.isPending || inhaleStartedAt != nil }

    /// Default remains Steven's original Morse behavior. The hybrid demo can
    /// exclusively route classified symbols elsewhere, without changing detection.
    public private(set) var morseEnabled = true
    private var morseNotBefore: Double?
    public var canSwitchMode: Bool {
        !isPending && decoder.symbols.isEmpty && decoder.wordGapRemaining(now: now) == nil
            && composer.currentWord.isEmpty
    }

    /// Never flush or speak a partial word while switching. The host must wait
    /// for a clean boundary, and may discard queued breaths from before resume.
    @discardableResult
    public func setMorseRouting(_ enabled: Bool, notBefore: Double? = nil) -> Bool {
        guard enabled != morseEnabled else { return true }
        guard !isPending, enabled || canSwitchMode else { return false }
        if !enabled { _ = composer.handle(.idle) }
        decoder = MorseDecoder(config: decoder.config)
        morseNotBefore = enabled ? notBefore : nil
        morseEnabled = enabled
        return true
    }

    public func handle(_ event: SourceEvent) -> [EngineOutput] {
        var out: [EngineOutput] = []
        switch event {
        case .sample(let sample):
            now = max(now, sample.time)
            let source = pipeline.activeSignal
            let breaths = pipeline.ingest(sample)
            if let active = pipeline.activeSignal, active != source {
                decoder.config = active == .hr ? config.perSecondHRDecoder : config.decoder
                out.append(.signalChanged(active))
            }
            for breath in breaths { out += accept(breath) }
        case .breath(let breath):
            now = max(now, breath.end)
            // A timed breath ends the inhale itself; clearing it first would let a gap fire before the breath counts.
            if breath.origin == .direct { inhaleStartedAt = nil }
            out += accept(breath)
        case .activity(let active, let time):
            now = max(now, time)
            inhaleStartedAt = active ? time : nil
        case .tick(let time):
            now = max(now, time)
        }
        out += advance()
        return out
    }

    private func accept(_ breath: BreathEvent) -> [EngineOutput] {
        let classifier = breath.origin == .direct ? config.timedClassifier
            : pipeline.activeSignal == .hr ? config.perSecondHRClassifier : config.heartRateClassifier
        let symbol = classifier.classify(breath)
        if morseEnabled, morseNotBefore.map({ breath.start >= $0 }) ?? true {
            decoder.receive(symbol, at: breath.end)
        }
        return [.symbol(symbol, breath)]
    }

    private func advance() -> [EngineOutput] {
        guard morseEnabled else { return [] }
        var out: [EngineOutput] = []
        for decoded in decoder.tick(now: now, pending: isPending) {
            out.append(.decoded(decoded))
            if case .letter = decoded { out.append(.effect(.buzz)) }
            out += composer.handle(decoded).map(EngineOutput.effect)
        }
        return out
    }
}
