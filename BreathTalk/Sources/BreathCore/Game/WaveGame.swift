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
    /// Reply round: the ball reached a reply. Nothing is said until the reply server confirms it (a short breath),
    /// and a long breath cancels it.
    case preview(WaveChoice)
    /// Reply round: a breath after the preview, the confirm or cancel. The reply server decides which.
    case replyBreath(Symbol)
    /// The game (or a reply round) started: a deep breath, or the Go button. The deep breath itself picks nothing.
    case started
    /// A breath before the start. Nothing counts until a deep breath or Go.
    case notStarted(Symbol)
    /// Started, then no breath for a long while and no word picked (a start by mistake, or nobody breathing words):
    /// the same words wait for the next start instead of paging on.
    case stopped
}

/// How the reply server settled a reply round (`WaveGame.resolveReply`).
public enum ReplyOutcome: Sendable, Equatable {
    /// Confirmed with a short breath after the preview: say this reply.
    case confirmed(String)
    /// Back to the start of the same replies (a long breath cancelled the preview, an unsure breath, a timeout).
    case restart
    /// The menu closed (expired, cancelled, the link went): back to vocabulary words, nothing said.
    case ended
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
        /// Breathe each choice's line (`code`), or one breath picks the lit choice (`scan`).
        public var select = SelectMode.code
        /// Cross-off, EXPERIMENTAL: beats read inhale / exhale (guessed from heart rate) instead of breath / hold.
        public var inhaleExhale = false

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
        /// No breath for this long ends the sentence, or stops a game with no word yet.
        public var idleAfter = 45.0
        /// Scan mode: seconds each choice stays lit, how far before a breath's start to look up the lit choice (heart
        /// rate rises a little after the inhale starts), and quiet cycles through the choices before the next page.
        public var scanDwell = 5.0
        public var scanLookback = 1.5
        public var scanCycles = 2
        /// Cross-off: seconds per beat, and how long after a beat closes a breath that began in it may still show up
        /// (heart rate shows a breath a few seconds after the inhale starts). The beat holds while a breath that began
        /// in it may be forming. 6 s: in `sim`, 5 s beats merged a breath in one beat with one in the next (heart rate
        /// is still falling from the first), 26/32 picks right against 31/32 at 6 s.
        public var beatSeconds = 6.0
        public var beatGrace = 3.0
        /// Cross-off: how far before a breath's detected start to look up its beat. Smaller than scan's: the player
        /// breathes just after a beat opens, so a long lookback would push those breaths into the beat before.
        public var beatLookback = 0.5

        public init(stepTimeout: Double, refreshAfter: Double) {
            self.stepTimeout = stepTimeout
            self.refreshAfter = refreshAfter
        }

        /// Breaths found in heart rate: the second breath of a word shows within Morse's 16 s word gap. A page waits
        /// 15 s from "ready" for a breath to show; heart rate shows one up to ~4.5 s after the inhale starts, and the
        /// timers hold while it may be forming.
        public static let heartRate = Timing(stepTimeout: 16, refreshAfter: 15)
        /// The band's once-a-second heart rate shows every breath ~4 s later (Morse's gaps are 12 s / 24 s here).
        public static let perSecondHeartRate = Timing(stepTimeout: 24, refreshAfter: 22).scan(dwell: 6, lookback: 3)
            .beat(seconds: 7, grace: 4.5, lookback: 1)
        /// Breaths timed directly (spacebar, hold button): no detection lag.
        public static let direct = Timing(stepTimeout: 10, refreshAfter: 10).scan(dwell: 2.5, lookback: 0.3)
            .beat(seconds: 3, grace: 0.5, lookback: 0)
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
        /// The live breathing trace over the breath threshold (0 at baseline, 1 at the threshold, below 0 as heart rate
        /// falls on the exhale, from -0.8 to 1.2), or 1 while a key is held.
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
    public internal(set) var breaths: [SymbolKind] = []
    /// Challenge mode: the choice to reach this round.
    public private(set) var target: Int?
    public private(set) var score = Score()
    /// Whether choices have been dealt at least once.
    public private(set) var isDealt = false
    /// The reply menu on screen, if this round's choices are the reply server's cards instead of vocabulary words.
    public private(set) var replyMenu: String?
    /// What the caregiver said, when the reply menu came from it.
    public private(set) var replyTranscript: String?
    /// The reply the ball reached, waiting for the server to confirm it.
    public private(set) var previewed: Int?
    /// Whether the game has started: a deep breath or Go (`start`). Breaths before it don't count, so ordinary
    /// breathing while the game waits can't pick a word. Every reply menu, and the game after any 45 s quiet spell,
    /// waits for its own start, so a breath already on its way when they appear can't pick one either.
    public internal(set) var started = false
    /// Go (or a start breath) arrived while the band was still settling. Beats stay cleared until
    /// `startDeferredCrossOffBeats`, so the timer doesn't score holds before a baseline exists and
    /// isn't frozen by `hold`.
    public internal(set) var crossOffBeatsDeferred = false
    /// Every word option for the current context, best first; pages are slices of it.
    var options: [VocabEntry] = []
    /// When this page appeared, or the ball last went back; the page timer counts from here.
    private var dealtAt = 0.0
    /// When this round's first words appeared, for timing words.
    private var roundStartedAt = 0.0
    /// End of the last breath counted in this word.
    var lastBreath: Double?
    /// The last breath or pick, for the idle rule.
    var lastActivity = 0.0
    var pickedSinceIdle = false
    private var rng: SeededRandom
    /// Scan mode: the highlight over the choices (or over Say it / Back once the ball reached a reply).
    public private(set) var cursor: ScanCursor?
    /// Set while a scan pick feeds the lit choice's line through `receive`.
    private var feedingScan = false
    /// Cross-off: the round's beats (`CrossOffGame.swift`), and each beat's verdict for the screens.
    public internal(set) var beats: CrossOffRound?
    public internal(set) var verdicts: [CrossOffVerdict] = []
    var verdictSerial = 0
    /// Set while a cross-off verdict feeds its symbol through `receive`.
    var feedingCrossOff = false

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
        guard started, replyMenu == nil, breaths.isEmpty, !choices.isEmpty, config.select != .crossoff else { return nil }
        if let cursor { return cursor.remaining(untilSteps: cursor.count * timing.scanCycles, at: now) }
        return max(0, timing.refreshAfter - (now - max(dealtAt, lastBreath ?? -.infinity)))
    }

    /// Seconds until a part-way word goes back to the start, or nil when none is part-way.
    public func stepRemaining(now: Double) -> Double? {
        guard replyMenu == nil, !breaths.isEmpty, let last = lastBreath, config.select != .crossoff else { return nil }
        return max(0, timing.stepTimeout - (now - last))
    }

    /// The choices whose line still matches the breaths so far.
    public var remaining: [Int] {
        choices.indices.filter { choices[$0].pattern.starts(with: breaths) }
    }

    /// New word options for the current context (start of a sentence, after a word), best first. Shows page 0.
    public mutating func deal(_ options: [VocabEntry], now: Double) -> GameEvent {
        clearReply()
        self.options = options
        isDealt = true
        roundStartedAt = now
        return show(page: 0, now: now)
    }

    /// Counts a breath. `deep` says it was clearly bigger than a normal breath: before the start, the start.
    /// `startedAt` is when the breath began (scan mode looks up the choice lit then); it defaults to `time`.
    public mutating func receive(_ symbol: Symbol, at time: Double, deep: Bool = false, startedAt: Double? = nil) -> [GameEvent] {
        if config.select == .scan, !feedingScan, started { return receiveScan(symbol, at: time, startedAt: startedAt ?? time) }
        if config.select == .crossoff, !feedingCrossOff, started { return receiveCrossOff(symbol, at: time, startedAt: startedAt ?? time) }
        lastActivity = max(lastActivity, time)
        guard !choices.isEmpty else { return [] }
        if !started {
            guard deep else { return [.notStarted(symbol)] }
            return start(now: time)
        }
        if replyMenu != nil, previewed != nil { return [.replyBreath(symbol)] }
        lastBreath = time
        breaths.append(symbol.kind)
        let left = remaining
        var out: [GameEvent] = [.step(symbol, remaining: left)]
        if replyMenu != nil {
            // The server holds the pattern too and has the last word; a line with no reply is its reset to mirror.
            if let index = left.first, choices[index].pattern.count == breaths.count {
                previewed = index
                out.append(.preview(choices[index]))
            }
            return out
        }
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

    /// Starts the game or reply round on screen (the Go button; a deep breath does the same). Empty if already started.
    public mutating func start(now: Double) -> [GameEvent] {
        guard !started else { return [] }
        started = true
        lastActivity = max(lastActivity, now)
        dealtAt = now
        roundStartedAt = now
        resetCursor(now: now)
        return [.started]
    }

    /// Stops the game where it stands (its screen went away): the word in progress is dropped, and the next one waits
    /// for its own start. False if it hadn't started.
    public mutating func stop(now: Double) -> Bool {
        guard started else { return false }
        started = false
        crossOffBeatsDeferred = false
        breaths = []
        lastBreath = nil
        hold(now: now)  // a fresh beat clock, as before any start
        return true
    }

    /// Parks the cross-off beat clock until the detector has a baseline. `started` stays true so Go isn't lost.
    public mutating func deferCrossOffBeats() {
        guard config.select == .crossoff, started else { return }
        crossOffBeatsDeferred = true
        beats = nil
    }

    /// Opens beat 0 from `now` once settle has ended after a deferred start.
    public mutating func startDeferredCrossOffBeats(now: Double) {
        guard crossOffBeatsDeferred, started, config.select == .crossoff else { return }
        crossOffBeatsDeferred = false
        lastActivity = max(lastActivity, now)
        dealtAt = now
        roundStartedAt = now
        resetBeats(now: now)
    }

    /// Advances the timers. While a breath may be forming (`pending`), nothing fires. Before the start nothing runs:
    /// no paging, no idle. Cross-off runs its beat instead (`tickCrossOff`), from when the breath forming now began
    /// and the trace level.
    public mutating func tick(now: Double, pending: Bool, formingSince: Double? = nil,
                              level: (time: Double, value: Double)? = nil) -> [GameEvent] {
        guard started else {
            hold(now: now)
            return []
        }
        if config.select == .crossoff { return tickCrossOff(now: now, formingSince: formingSince, level: level) }
        // The highlight holds while a breath may be forming, and scans reply cards too.
        advanceCursor(now: now, pending: pending)
        // A reply round waits on the reply server: it has its own timeouts, and resets through `syncReply`.
        guard !pending, replyMenu == nil else { return [] }
        if let left = stepRemaining(now: now), left <= 0 {
            restart(at: now)
            return [.reset]
        }
        // Idle before paging: a page due at the same moment would show for a single frame before the new sentence.
        if now - lastActivity >= idleAfter {
            // Nobody is breathing words: the next one waits for a start.
            started = false
            guard pickedSinceIdle else { return [.stopped] }
            // The sentence is over.
            pickedSinceIdle = false
            return [.idle]
        }
        if let left = refreshRemaining(now: now), left <= 0 {
            return [show(page: page + 1, now: now)]
        }
        return []
    }

    /// Shows the reply server's cards as this round's lines, each on the server's own code (`..` is two short
    /// breaths), so the line the ball ends on is the reply the server decodes. Nil (and nothing changes) in challenge
    /// mode, or if the cards' codes can't be lines: empty, not dots and dashes, uneven lengths, or repeated.
    public mutating func dealReplies(menuID: String, cards: [ReplyState.Card], transcript: String?,
                                     now: Double) -> GameEvent? {
        guard !config.challenge, !menuID.isEmpty, !cards.isEmpty else { return nil }
        let patterns = cards.map { card in card.code.compactMap { SymbolKind(rawValue: $0) } }
        guard let length = patterns.first?.count, length > 0,
              zip(patterns, cards).allSatisfy({ $0.count == length && $0.count == $1.code.count }),
              Set(cards.map(\.code)).count == cards.count else { return nil }
        choices = zip(cards, patterns).map { WaveChoice(text: $0.text, isPhrase: true, pattern: $1) }
        replyMenu = menuID
        replyTranscript = transcript
        previewed = nil
        started = false
        target = nil
        breaths = []
        lastBreath = nil
        isDealt = true
        dealtAt = now
        roundStartedAt = now
        resetCursor(now: now)
        return .round(choices, page: 0, target: nil)
    }

    /// Settles the reply round the way the reply server did. Empty if no reply round is up. `.confirmed` reports the
    /// pick (the engine says it); `.ended` reports nothing, and the engine deals vocabulary words again.
    public mutating func resolveReply(_ outcome: ReplyOutcome, now: Double) -> [GameEvent] {
        guard replyMenu != nil else { return [] }
        lastActivity = max(lastActivity, now)
        switch outcome {
        case .confirmed(let text):
            // Only the reply on screen, and only once the ball reached it.
            guard let index = previewed, choices[index].text == text else { return [] }
            let choice = choices[index]
            let pick = GameEvent.picked(choice, hit: scorePick(index, at: now))
            clearReply()
            choices = []
            pickedSinceIdle = true
            return [pick]
        case .restart:
            guard previewed != nil || !breaths.isEmpty else { return [] }
            previewed = nil
            restart(at: now)
            return [.reset]
        case .ended:
            clearReply()
            choices = []
            breaths = []
            lastBreath = nil
            return []
        }
    }

    private mutating func clearReply() {
        replyMenu = nil
        replyTranscript = nil
        previewed = nil
    }

    /// Holds every timer at `now` (the detector is still measuring the resting noise level, so no breath can count).
    public mutating func hold(now: Double) {
        dealtAt = now
        roundStartedAt = now
        lastActivity = now
        if lastBreath != nil { lastBreath = now }
        // Cross-off, once started: the beat is already running. Restarting it here froze the ring at a full beat
        // while the band settled.
        if config.select == .crossoff, started { return }
        resetCursor(now: now)
    }

    /// Holds the step and page timers at `now` while heart rate falls back after a breath that counted at its peak, so
    /// they count from "ready". Word times and the idle rule keep counting.
    public mutating func relax(now: Double) {
        relaxCrossOff(now: now)
        if lastBreath != nil {
            lastBreath = now
        } else {
            dealtAt = now
        }
    }

    mutating func show(page requested: Int, now: Double) -> GameEvent {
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
        resetCursor(now: now)
        return .round(choices, page: page, target: target)
    }

    /// Sends a part-way word back to the start (the undo breath). False when no word is part-way.
    public mutating func cancelWord(at time: Double) -> Bool {
        guard !breaths.isEmpty else { return false }
        restart(at: time)
        return true
    }

    private mutating func restart(at time: Double) {
        breaths = []
        lastBreath = nil
        dealtAt = time
        resetCursor(now: time)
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

// MARK: Scanning

extension WaveGame.Timing {
    /// The same timing with its scan dwell and lookback.
    public func scan(dwell: Double, lookback: Double) -> WaveGame.Timing {
        var timing = self
        timing.scanDwell = dwell
        timing.scanLookback = lookback
        return timing
    }

    /// The same timing with its cross-off beat and grace.
    public func beat(seconds: Double, grace: Double, lookback: Double? = nil) -> WaveGame.Timing {
        var timing = self
        timing.beatSeconds = seconds
        timing.beatGrace = grace
        if let lookback { timing.beatLookback = lookback }
        return timing
    }
}

extension WaveGame {
    /// Scan mode, once started: the lit choice (or 0 = Say it, 1 = Back while confirming a reply).
    public var scanLit: Int? { started ? cursor?.lit : nil }

    /// Scan mode: the ball reached a reply, and Say it / Back are scanned instead of the cards.
    public var isConfirmScan: Bool { cursor != nil && replyMenu != nil && previewed != nil }

    /// Scan mode: seconds until the highlight steps on.
    public func scanStepRemaining(now: Double) -> Double? { started ? cursor?.stepRemaining(at: now) : nil }

    /// Scan mode: how far through its dwell the lit option is, 0…1.
    public func scanFraction(now: Double) -> Double? { started ? cursor?.fraction(at: now) : nil }

    /// No breath for this long ends the sentence or stops the game. Scanning takes one breath per word, so it waits
    /// for two quiet pages and a step instead of the breath-per-few-seconds limit.
    var idleAfter: Double {
        if config.select == .crossoff {
            return max(timing.idleAfter, Double(2 * crossOffNeeded + 1) * timing.beatSeconds + timing.beatGrace)
        }
        guard let cursor, config.select == .scan else { return timing.idleAfter }
        return max(timing.idleAfter, (2 * Double(cursor.count * timing.scanCycles) + 1) * timing.scanDwell)
    }

    mutating func resetCursor(now: Double) {
        cursor = config.select == .scan && !choices.isEmpty
            ? ScanCursor(count: choices.count, dwell: timing.scanDwell, now: now) : nil
        resetBeats(now: now)
    }

    mutating func advanceCursor(now: Double, pending: Bool) {
        cursor?.dwell = timing.scanDwell
        cursor?.advance(to: now, hold: pending)
    }

    /// One breath, any length: picks the choice lit `scanLookback` before it started, by feeding that choice's line
    /// through the usual steps (so a pick, a reply preview and the score all come out as in code mode). While
    /// confirming a reply it sends the server a short breath for Say it or a long one for Back. A breath that started
    /// before these options appeared picks nothing.
    mutating func receiveScan(_ symbol: Symbol, at time: Double, startedAt: Double) -> [GameEvent] {
        lastActivity = max(lastActivity, time)
        guard !choices.isEmpty, let index = cursor?.option(at: startedAt - timing.scanLookback) else { return [] }
        if replyMenu != nil, previewed != nil {
            return [.replyBreath(Symbol(kind: index == 0 ? .dot : .dash, measure: symbol.measure))]
        }
        feedingScan = true
        defer { feedingScan = false }
        var out: [GameEvent] = []
        for kind in choices[index].pattern {
            out += receive(Symbol(kind: kind, measure: symbol.measure), at: time)
        }
        if replyMenu != nil, previewed != nil {
            cursor = ScanCursor(count: ScanCursor.confirmLabels.count, dwell: timing.scanDwell, now: time)
        }
        return out
    }
}
