import Foundation

/// What the signal checks have to say, once per change (`SignalWatch`, the detector's settle).
public enum SignalNotice: Sendable, Equatable {
    /// Beats aren't steady enough to measure the resting noise: the settle waits (coverage over the steady window).
    case waitingForSteadyBeats(coverage: Double)
    /// Beats came steadily for the whole steady window: the settle runs.
    case steadyBeats(coverage: Double)
    /// Beats never got steady, and the settle stopped waiting for them (`maxGateSeconds`).
    case gaveUpWaiting(seconds: Double)
    /// The heart-rate grid jumped this many seconds during the settle, which pauses to leave the jump out.
    case settleGap(seconds: Double)
    /// The settle measured σ over the limit and runs again (attempt of at most `of`).
    case noisyRestart(sigma: Double, limit: Double, attempt: Int, of: Int)
    /// Out of restarts, the noisy σ stands, and the threshold is capped.
    case noisyAccepted(sigma: Double, threshold: Double)
    /// Too few beats lately: breaths are held back until the signal recovers.
    case weak(coverage: Double, gap: Double)
    /// Beats came steadily again: breaths count.
    case recovered(coverage: Double)
    /// A breath was found while the signal was weak, and dropped.
    case heldBreath
    /// Cross-off: a breath under the minimum peak (σ multiples) was left out, so normal breathing reads as a hold.
    case smallBreath(peak: Double, min: Double)
}

/// Watches beat coverage and decides when breaths can be trusted. Before the noise level is set it gates the settle:
/// a settle measured on a loose band's islands of beats freezes a σ that's far too high. After, it holds reads while
/// the signal is weak, so a few stray beats can't spell letters or pick words.
public struct SignalWatch: Sendable {
    public struct Config: Sendable {
        /// Steady: at least this share of the last `steadySeconds` covered by beats.
        public var steadyCoverage = 0.7
        public var steadySeconds = 10.0
        /// The gate acts only this long after the first beat (seconds), then the settle runs anyway: a band that never
        /// gets steady would otherwise never settle. The noisy restart and the threshold cap still guard it. Each time
        /// the gate closes the settle starts over, so this bounds the delay to about this long.
        public var maxGateSeconds = 30.0
        /// Once the settle has seen steady beats, the gate closes again only under this coverage.
        public var gateCloseCoverage = 0.5
        /// Weak: less than this share of the last `weakSeconds` covered, or no beat for `maxGapSeconds`.
        public var weakCoverage = 0.4
        public var weakSeconds = 20.0
        public var maxGapSeconds = 10.0
        /// Beats land up to this late (on the band of 2026-12-05 the newest beat was 1–1.5 s old when it arrived), so
        /// coverage is judged on windows ending this long ago.
        public var deliveryLag = 1.5
        /// The settle waits for steady beats.
        public var startGate = true
        /// Breaths are held back while the signal is weak.
        public var hold = true
        /// While holding, a breath this trustworthy still counts (`BreathConfidence`): its own stretch of beats was
        /// clean. On the accuracy recording of 2026-12-05 the signal was weak a quarter of the time, and holding every
        /// breath then cost three of five correct trials.
        public var holdPassConfidence = 0.5

        public init() {}
    }

    public enum State: Sendable, Equatable {
        /// The settle waits for steady beats.
        case waitingForSteadyBeats
        /// Breaths count (or the settle runs).
        case reading
        /// The signal is weak: breaths are dropped.
        case holding(since: Double)
    }

    public var config: Config
    public private(set) var state = State.reading
    /// Breaths that started before this were found on a weak signal (the end of the last hold).
    public private(set) var holdEndedAt: Double?
    /// The settle has seen a full steady window, so only a weak signal closes the gate again.
    private var gateOpened = false
    /// The gate has stopped acting (`maxGateSeconds`).
    public private(set) var gateDone = false

    public init(config: Config = Config()) {
        self.config = config
    }

    public var isHolding: Bool { if case .holding = state { true } else { false } }
    public var isWaitingForSteadyBeats: Bool { state == .waitingForSteadyBeats }

    /// What the watch wants done after `observe`.
    public enum Action: Sendable, Equatable {
        case none
        /// Start the settle over from this time.
        case restartSettle(at: Double)
    }

    /// Re-judges the signal at `now`. `settled` says whether the noise level is known yet.
    public mutating func observe(now: Double, coverage: BeatCoverage, settled: Bool) -> (Action, [SignalNotice]) {
        guard let first = coverage.firstTime else { return (.none, []) }
        let end = now - config.deliveryLag
        if !settled {
            guard config.startGate, !gateDone else { return (.none, []) }
            if now - first >= config.maxGateSeconds {
                gateDone = true
                guard state == .waitingForSteadyBeats else { return (.none, []) }
                state = .reading
                return (.restartSettle(at: now), [.gaveUpWaiting(seconds: now - first)])
            }
            // Too early to judge: the first few seconds of beats.
            let start = max(first, end - config.steadySeconds)
            guard end - start >= 3, let covered = coverage.coverage(from: start, to: end) else { return (.none, []) }
            let gap = now - (coverage.lastTime ?? now)
            if state == .waitingForSteadyBeats {
                guard covered >= config.steadyCoverage, gap <= config.maxGapSeconds, end - start >= config.steadySeconds else {
                    return (.restartSettle(at: now), [])
                }
                state = .reading
                gateOpened = true
                // The steady window itself stands in for the settle's skip, so a settle that waited still takes 30 s
                // from when the beats came good.
                return (.restartSettle(at: max(first, end - config.steadySeconds)), [.steadyBeats(coverage: covered)])
            }
            // Open, it closes again only on a weak signal: on the band of 2026-12-05 coverage hovered around 70%, and
            // one threshold both ways kept starting the settle over.
            let threshold = gateOpened ? config.gateCloseCoverage : config.steadyCoverage
            guard covered < threshold || gap > config.maxGapSeconds else {
                gateOpened = gateOpened || end - start >= config.steadySeconds
                return (.none, [])
            }
            state = .waitingForSteadyBeats
            gateOpened = false
            return (.restartSettle(at: now), [.waitingForSteadyBeats(coverage: covered)])
        }
        if state == .waitingForSteadyBeats { state = .reading }
        guard config.hold else { return (.none, []) }
        let gap = now - (coverage.lastTime ?? now)
        switch state {
        case .reading:
            let start = max(first, end - config.weakSeconds)
            guard end - start >= config.steadySeconds, let covered = coverage.coverage(from: start, to: end) else {
                return (.none, [])
            }
            if covered < config.weakCoverage || gap > config.maxGapSeconds {
                state = .holding(since: now)
                return (.none, [.weak(coverage: covered, gap: coverage.longestGap(from: start, to: now))])
            }
        case .holding:
            // Steady again, and the longer window clear of weak with room to spare, so it can't drop straight back.
            let covered = coverage.coverage(from: end - config.steadySeconds, to: end) ?? 0
            let longer = coverage.coverage(from: end - config.weakSeconds, to: end) ?? 0
            if covered >= config.steadyCoverage, longer >= config.weakCoverage + 0.1, gap <= config.maxGapSeconds {
                state = .reading
                holdEndedAt = now
                return (.none, [.recovered(coverage: covered)])
            }
        case .waitingForSteadyBeats:
            break
        }
        return (.none, [])
    }

    /// Whether a breath found now should be dropped: the signal is weak (or was when the breath began) and the breath's
    /// own beats weren't clean either.
    public func holds(_ breath: BreathEvent) -> Bool {
        guard config.hold, breath.origin == .detected, (breath.confidence ?? 0) < config.holdPassConfidence else { return false }
        return isHolding || breath.start < (holdEndedAt ?? -.infinity)
    }
}

extension SignalNotice {
    /// The line every screen shows for it (terminal, web log, phone).
    public var text: String {
        func percent(_ x: Double) -> String { "\(Int((x * 100).rounded()))%" }
        switch self {
        case .waitingForSteadyBeats(let coverage):
            return "adjust the band: waiting for steady beats (coverage \(percent(coverage)) over 10 s)"
        case .steadyBeats(let coverage):
            return "beats steady (coverage \(percent(coverage))): warming up"
        case .gaveUpWaiting(let seconds):
            return String(format: "beats still patchy after %.0f s: warming up anyway (snug the band for a better read)", seconds)
        case .settleGap(let seconds):
            return String(format: "beats stopped for %.0f s: the warm-up leaves that out", seconds)
        case .noisyRestart(let sigma, let limit, let attempt, let of):
            return String(format: "noisy start: σ %.1f bpm is over %.1f, warming up again (%d of %d): sit still, snug the band",
                          sigma, limit, attempt, of)
        case .noisyAccepted(let sigma, let threshold):
            return String(format: "noisy start kept: σ %.1f bpm, breath threshold %.1f bpm", sigma, threshold)
        case .weak(let coverage, let gap):
            return String(format: "weak signal, adjust the band (beat coverage %@ over 20 s, gap %.0f s)", percent(coverage), gap)
        case .recovered(let coverage):
            return "signal back (coverage \(percent(coverage))): reading breaths again"
        case .heldBreath:
            return "breath held back: weak signal"
        case .smallBreath(let peak, let min):
            return String(format: "small breath ignored (peak %.1fσ, a breath here needs %.1fσ)", peak, min)
        }
    }
}
