import Foundation

/// One word choice in a round: what it says, and the breaths that pick it (its wave line).
public struct WaveChoice: Sendable, Equatable {
    public var text: String
    public var isPhrase: Bool
    /// Short breaths are narrow hills on the line, long breaths wide ones.
    public var pattern: [SymbolKind]

    public init(text: String, isPhrase: Bool, pattern: [SymbolKind]) {
        self.text = text
        self.isPhrase = isPhrase
        self.pattern = pattern
    }

    /// The pattern as dots and dashes (`.-` is short then long).
    public var code: String { String(pattern.map(\.rawValue)) }
}

public enum GameEvent: Sendable, Equatable {
    /// New choices on screen: a fresh round (page 0), or the next page after a quiet spell. In challenge mode,
    /// `target` is the choice to reach.
    case round([WaveChoice], page: Int, target: Int?)
    /// A breath counted; `remaining` are the choices whose line still matches. A breath near the short/long cutoff
    /// (`symbol.uncertain`) counts as its likelier reading, as in Morse: every line is a valid word, so there's no
    /// invalid reading to rule out, and refusing it would send the ball back on about one breath in four.
    case step(Symbol, remaining: [Int])
    /// The ball reached a word. In challenge mode, `hit` says whether it was the target.
    case picked(WaveChoice, hit: Bool?)
    /// Part of a word, then nothing for a while: the ball went back to the start of the lines.
    case reset
    /// No word for a long while; the sentence is over.
    case idle
}

/// The wave game: each round shows a few word choices, each on its own line of short and long breath hills. Every
/// breath moves the ball along the lines that still match it; the last line left at the end of the pattern is the
/// word.
///
/// Fixed-length patterns (2 breaths for 4 choices, 3 for 8) mean no line is the start of another, so a word is picked
/// the moment its last breath counts, without waiting for a pause, and a single sigh can never pick one.
public struct WaveGame: Sendable {
    public struct Config: Sendable, Equatable {
        /// Breaths per word: 2 gives 4 choices, 3 gives 8.
        public var breathsPerWord = 2
        /// One choice per round is the target, and picks are scored against it.
        public var challenge = false
        /// Picks the challenge targets.
        public var seed: UInt64 = 1

        public init(breathsPerWord: Int = 2, challenge: Bool = false, seed: UInt64 = 1) {
            self.breathsPerWord = breathsPerWord
            self.challenge = challenge
            self.seed = seed
        }

        public var choiceCount: Int { 1 << breathsPerWord }
    }

    public struct Timing: Sendable, Equatable {
        /// Part of a word, then this long with no breath: the ball goes back to the start.
        public var stepTimeout: Double
        /// A round with no breath for this long shows the next page of words.
        public var refreshAfter: Double
        /// No word for this long ends the sentence.
        public var idleAfter = 45.0

        public init(stepTimeout: Double, refreshAfter: Double) {
            self.stepTimeout = stepTimeout
            self.refreshAfter = refreshAfter
        }

        /// Breaths found in heart rate: the second breath of a word shows within Morse's 16 s word gap. A page waits
        /// 15 s from "ready" for a breath to show; heart rate shows one up to ~4.5 s after the inhale starts, and the
        /// timers hold while it may be forming.
        public static let heartRate = Timing(stepTimeout: 16, refreshAfter: 15)
        /// The band's once-a-second heart rate shows every breath ~4 s later (Morse's gaps are 12 s / 24 s here).
        public static let perSecondHeartRate = Timing(stepTimeout: 24, refreshAfter: 22)
        /// Breaths timed directly (spacebar, hold button): no detection lag.
        public static let direct = Timing(stepTimeout: 10, refreshAfter: 10)
    }

    /// Challenge-mode tally, plus how long words take in any mode.
    public struct Score: Sendable, Equatable {
        public var hits = 0
        public var misses = 0
        public var streak = 0
        public var bestStreak = 0
        public var picks = 0
        /// From a round's first words appearing (a new sentence, or after a word) to the pick, summed; pages and
        /// restarts in between count.
        public var seconds = 0.0

        public init() {}

        public var accuracy: Double? { hits + misses > 0 ? Double(hits) / Double(hits + misses) : nil }
        public var secondsPerWord: Double? { picks > 0 ? seconds / Double(picks) : nil }
    }

    /// Where to draw the ball.
    public struct Ball: Sendable, Equatable {
        /// Breaths counted so far in this word: the segment of the lines the ball is on.
        public var segment: Int
        /// Seconds into the breath forming now (key held, or the detector watching a rise), if one is.
        public var forming: Double?
        /// The live breathing trace over the breath threshold (0 at rest, 1 at the threshold), or 1 while a key is held.
        /// It shows the trace from a little under 2 s ago, interpolated, so it moves smoothly instead of once a beat.
        public var height: Double
        /// Short or long, if the forming breath were to end now (timed breaths only).
        public var leaning: SymbolKind?

        public init(segment: Int, forming: Double? = nil, height: Double = 0, leaning: SymbolKind? = nil) {
            self.segment = segment
            self.forming = forming
            self.height = height
            self.leaning = leaning
        }
    }

    public let config: Config
    /// The engine switches this when the heart-rate source changes.
    public var timing: Timing
    public private(set) var choices: [WaveChoice] = []
    public private(set) var page = 0
    /// Breaths counted in the word being picked.
    public private(set) var breaths: [SymbolKind] = []
    /// Challenge mode: the choice to reach this round.
    public private(set) var target: Int?
    public private(set) var score = Score()
    /// Whether choices have been dealt at least once.
    public private(set) var isDealt = false
    /// Every word option for the current context, best first; pages are slices of it.
    private var options: [VocabEntry] = []
    /// When this page appeared, or the ball last went back; the page timer counts from here.
    private var dealtAt = 0.0
    /// When this round's first words appeared, for timing words.
    private var roundStartedAt = 0.0
    /// End of the last breath counted in this word.
    private var lastBreath: Double?
    /// The last breath or pick, for the idle rule.
    private var lastActivity = 0.0
    private var pickedSinceIdle = false
    private var rng: SeededRandom

    public init(config: Config = Config(), timing: Timing = .heartRate) {
        self.config = config
        self.timing = timing
        rng = SeededRandom(seed: config.seed)
    }

    /// The breath patterns for `breaths` breaths, quickest first: fewest long breaths, then short breaths first.
    public static func patterns(breaths: Int) -> [[SymbolKind]] {
        guard breaths > 0 else { return [] }
        // Bit i (from the top) set = breath i is long; equal counts of long breaths sort by value, so short goes first.
        let codes = (0..<(1 << breaths)).sorted { a, b in
            a.nonzeroBitCount != b.nonzeroBitCount ? a.nonzeroBitCount < b.nonzeroBitCount : a < b
        }
        return codes.map { bits in
            (0..<breaths).map { i in bits & (1 << (breaths - 1 - i)) != 0 ? SymbolKind.dash : .dot }
        }
    }

    /// Seconds until the next page of words appears, or nil while a word is part-way.
    public func refreshRemaining(now: Double) -> Double? {
        guard breaths.isEmpty, !choices.isEmpty else { return nil }
        return max(0, timing.refreshAfter - (now - max(dealtAt, lastBreath ?? -.infinity)))
    }

    /// Seconds until a part-way word goes back to the start, or nil when none is part-way.
    public func stepRemaining(now: Double) -> Double? {
        guard !breaths.isEmpty, let last = lastBreath else { return nil }
        return max(0, timing.stepTimeout - (now - last))
    }

    /// The choices whose line still matches the breaths so far.
    public var remaining: [Int] {
        choices.indices.filter { choices[$0].pattern.starts(with: breaths) }
    }

    /// New word options for the current context (start of a sentence, after a word), best first. Shows page 0.
    public mutating func deal(_ options: [VocabEntry], now: Double) -> GameEvent {
        self.options = options
        isDealt = true
        roundStartedAt = now
        return show(page: 0, now: now)
    }

    public mutating func receive(_ symbol: Symbol, at time: Double) -> [GameEvent] {
        lastActivity = max(lastActivity, time)
        guard !choices.isEmpty else { return [] }
        lastBreath = time
        breaths.append(symbol.kind)
        let left = remaining
        var out: [GameEvent] = [.step(symbol, remaining: left)]
        if left.isEmpty {
            // A line with no word on it (a small vocabulary): start the word again.
            restart(at: time)
            out.append(.reset)
        } else if breaths.count >= config.breathsPerWord, let index = left.first {
            out.append(.picked(choices[index], hit: scorePick(index, at: time)))
            choices = []
            breaths = []
            lastBreath = nil
            pickedSinceIdle = true
        }
        return out
    }

    /// Advances the timers. While a breath may be forming (`pending`), nothing fires.
    public mutating func tick(now: Double, pending: Bool) -> [GameEvent] {
        guard !pending else { return [] }
        if let left = stepRemaining(now: now), left <= 0 {
            restart(at: now)
            return [.reset]
        }
        // Idle before paging: a page due at the same moment would show for a single frame before the new sentence.
        if pickedSinceIdle, now - lastActivity >= timing.idleAfter {
            pickedSinceIdle = false
            return [.idle]
        }
        if let left = refreshRemaining(now: now), left <= 0 {
            return [show(page: page + 1, now: now)]
        }
        return []
    }

    /// Holds every timer at `now` (the detector is still measuring the resting noise level, so no breath can count).
    public mutating func hold(now: Double) {
        dealtAt = now
        roundStartedAt = now
        lastActivity = now
        if lastBreath != nil { lastBreath = now }
    }

    /// Holds the step and page timers at `now` while heart rate falls back after a breath that counted at its peak, so
    /// they count from "ready". Word times and the idle rule keep counting.
    public mutating func relax(now: Double) {
        if lastBreath != nil {
            lastBreath = now
        } else {
            dealtAt = now
        }
    }

    private mutating func show(page requested: Int, now: Double) -> GameEvent {
        let count = config.choiceCount
        let pages = max(1, (options.count + count - 1) / count)
        page = requested % pages
        let slice = options.dropFirst(page * count).prefix(count)
        let patterns = Self.patterns(breaths: config.breathsPerWord)
        choices = zip(slice, patterns).map { WaveChoice(text: $0.text, isPhrase: $0.isPhrase, pattern: $1) }
        breaths = []
        lastBreath = nil
        dealtAt = now
        target = config.challenge && !choices.isEmpty ? Int(rng.next() % UInt64(choices.count)) : nil
        return .round(choices, page: page, target: target)
    }

    private mutating func restart(at time: Double) {
        breaths = []
        lastBreath = nil
        dealtAt = time
    }

    private mutating func scorePick(_ index: Int, at time: Double) -> Bool? {
        score.picks += 1
        score.seconds += max(0, time - roundStartedAt)
        guard let target else { return nil }
        let hit = index == target
        if hit {
            score.hits += 1
            score.streak += 1
            score.bestStreak = max(score.bestStreak, score.streak)
        } else {
            score.misses += 1
            score.streak = 0
        }
        return hit
    }
}
