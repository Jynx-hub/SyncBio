import Foundation

/// What an accuracy run reports as it goes.
public enum AccuracyEvent: Sendable, Equatable {
    /// The detector has its noise level; the first target follows.
    case warmedUp
    case prompted(index: Int, AccuracyTarget)
    /// A breath counted toward the current target, with what the target wanted at that position.
    case breath(Symbol, BreathEvent, expected: SymbolKind?)
    /// A late breath from the target before (it started before this prompt), counted there as a stray.
    case stray(Symbol, BreathEvent)
    case scored(AccuracyTrial)
    case finished
}

/// What the person breathing should do now, worked out from the engine's clock so it reads the same in the simulator.
public enum AccuracyCue: Sendable, Equatable {
    /// Breathe normally while the detector measures the resting noise level (0…1).
    case settling(progress: Double)
    /// Ready for breath `position` (from 0) of `total`. `kind` is nil past the end of the code. `closesIn` counts down
    /// to the trial closing without it: the letter gap after a breath, the no-breath timeout before the first.
    case ready(kind: SymbolKind?, position: Int, total: Int, closesIn: Double)
    /// A breath is forming (the heart rate is above the detector's low threshold, or the key is down), for `seconds`.
    case forming(seconds: Double)
    /// Every breath is in; the trial closes in `remaining` seconds unless another breath starts.
    case closing(remaining: Double)
    case finished
}

/// Prompts targets one at a time and scores each against the dots and dashes the real engine detects.
///
/// It feeds every source event to a `BreathTalkEngine` and keeps only the engine's breaths: the engine's own letters,
/// words and speech are ignored, because the session decides where each target starts and ends. A trial closes at the
/// earliest of:
/// - **complete**: the expected breaths are in, nothing is forming, and `settle` seconds have passed;
/// - **letter gap**: at least one breath, nothing forming, and the engine's letter gap has passed (so a missed breath
///   closes the trial instead of running into the next one);
/// - **timeout**: no breath at all within `noBreathTimeout`.
/// A breath that started before the current prompt is an earlier target's late tail, counted as a stray on the trial it
/// started in.
public final class AccuracySession {
    public struct Config: Sendable {
        /// Quiet after the last expected breath before the trial closes.
        public var settle = 2.5
        /// With no breath at all, the trial closes after this long.
        public var noBreathTimeout = 40.0
        /// Wait for the detector to measure the resting noise level before the first prompt (band and simulator; the
        /// spacebar needs no settling).
        public var waitForSettle = true

        public init() {}
    }

    public enum Phase: Sendable, Equatable {
        case warmingUp
        case trial(Int)
        case finished
    }

    public let deck: [AccuracyTarget]
    public let engine: BreathTalkEngine
    public let config: Config
    public private(set) var phase = Phase.warmingUp
    public private(set) var trials: [AccuracyTrial] = []
    /// The current trial's breaths so far.
    public private(set) var breaths: [AccuracyBreath] = []
    /// When the current target was prompted.
    public private(set) var promptedAt = 0.0
    private var lastBreathEnd: Double?

    public init(deck: [AccuracyTarget], engine: BreathTalkEngine, config: Config = Config()) {
        self.deck = deck
        self.engine = engine
        self.config = config
    }

    public var current: AccuracyTarget? {
        if case .trial(let i) = phase { return deck[i] }
        return nil
    }

    public var isFinished: Bool { phase == .finished }

    public func handle(_ event: SourceEvent) -> [AccuracyEvent] {
        var out: [AccuracyEvent] = []
        for case .symbol(let symbol, let breath) in engine.handle(event) {
            out += receive(symbol, breath)
        }
        out += advance()
        return out
    }

    public func cue() -> AccuracyCue {
        let now = engine.now
        switch phase {
        case .warmingUp:
            return .settling(progress: engine.pipeline.detector.settleProgress)
        case .finished:
            return .finished
        case .trial(let i):
            if let since = engine.inhaleStartedAt ?? engine.pipeline.detector.pendingSince {
                return .forming(seconds: now - since)
            }
            let target = deck[i]
            if let last = lastBreathEnd {
                if breaths.count >= target.code.count { return .closing(remaining: max(0, config.settle - (now - last))) }
                let gap = engine.decoder.config.letterGap
                return .ready(kind: target.symbols[breaths.count], position: breaths.count, total: target.code.count,
                              closesIn: max(0, gap - (now - last)))
            }
            return .ready(kind: target.symbols.first, position: 0, total: target.code.count,
                          closesIn: max(0, config.noBreathTimeout - (now - promptedAt)))
        }
    }

    private func receive(_ symbol: Symbol, _ breath: BreathEvent) -> [AccuracyEvent] {
        // Breaths before the first prompt or after the last target belong to no trial.
        guard case .trial(let i) = phase else { return [] }
        if breath.start < promptedAt {
            // Counted on the trial it started in; one that started before the first prompt was warm-up breathing.
            guard let owner = trials.lastIndex(where: { $0.promptedAt <= breath.start }) else { return [] }
            trials[owner].strays += 1
            return [.stray(symbol, breath)]
        }
        let target = deck[i]
        let expected = breaths.count < target.symbols.count ? target.symbols[breaths.count] : nil
        breaths.append(AccuracyBreath(symbol, breath, expected: expected))
        lastBreathEnd = max(lastBreathEnd ?? breath.end, breath.end)
        return [.breath(symbol, breath, expected: expected)]
    }

    private func advance() -> [AccuracyEvent] {
        let now = engine.now
        switch phase {
        case .finished:
            return []
        case .warmingUp:
            guard !config.waitForSettle || engine.pipeline.detector.sigma != nil else { return [] }
            return [.warmedUp] + prompt(0, at: now)
        case .trial(let i):
            guard !engine.isPending, let reason = closeReason(for: deck[i], now: now) else { return [] }
            let trial = AccuracyTrial(index: i, target: deck[i], breaths: breaths, closeReason: reason, promptedAt: promptedAt,
                                      closedAt: now, maxFlips: engine.decoder.config.maxFlips)
            trials.append(trial)
            var out: [AccuracyEvent] = [.scored(trial)]
            if i + 1 < deck.count {
                out += prompt(i + 1, at: now)
            } else {
                phase = .finished
                out.append(.finished)
            }
            return out
        }
    }

    private func closeReason(for target: AccuracyTarget, now: Double) -> AccuracyTrial.CloseReason? {
        guard let last = lastBreathEnd else {
            return now - promptedAt >= config.noBreathTimeout ? .timeout : nil
        }
        let quiet = now - last
        if breaths.count >= target.code.count, quiet >= config.settle { return .complete }
        if quiet >= engine.decoder.config.letterGap { return .letterGap }
        return nil
    }

    private func prompt(_ index: Int, at now: Double) -> [AccuracyEvent] {
        phase = .trial(index)
        promptedAt = now
        breaths = []
        lastBreathEnd = nil
        return [.prompted(index: index, deck[index])]
    }
}
