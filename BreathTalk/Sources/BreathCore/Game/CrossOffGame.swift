import Foundation

// MARK: Symbols and codes

/// What one beat of the cross-off game read. Breath / hold is the default; inhale / exhale (with neutral) is the
/// EXPERIMENTAL mode, guessed from heart rate. B and I travel as a short breath (`.dot`), H and E as a long one (`.dash`),
/// so cross-off reuses the game's lines, its picks and the reply server's dot/dash card codes unchanged.
public enum BeatSymbol: String, Sendable, Equatable, CaseIterable {
    case breath = "B"
    case hold = "H"
    case inhale = "I"
    case exhale = "E"
    /// Experimental mode only: no clear inhale or exhale. Nothing is crossed off and the beat repeats.
    case neutral = "N"

    /// The breath kind this beat feeds the game, or nil for neutral.
    public var kind: SymbolKind? {
        switch self {
        case .breath, .inhale: .dot
        case .hold, .exhale: .dash
        case .neutral: nil
        }
    }

    public static func symbol(for kind: SymbolKind, inhaleExhale: Bool) -> BeatSymbol {
        kind == .dot ? (inhaleExhale ? .inhale : .breath) : (inhaleExhale ? .exhale : .hold)
    }
}

/// Codes for the cross-off options: every option gets a code of the same length, so no code is the start of another
/// and each one can be reached.
public enum CrossOffCodes {
    /// Beats per code for `count` options: ceil(log2 count), at least 1.
    public static func beats(for count: Int) -> Int {
        var beats = 1
        while (1 << beats) < count { beats += 1 }
        return beats
    }

    /// The first `count` codes, fewest holds (or exhales) first, so the all-hold code goes last.
    public static func assign(count: Int, inhaleExhale: Bool = false) -> [[BeatSymbol]] {
        guard count > 0 else { return [] }
        return WaveGame.patterns(breaths: beats(for: count)).prefix(count).map { pattern in
            pattern.map { BeatSymbol.symbol(for: $0, inhaleExhale: inhaleExhale) }
        }
    }

    /// A choice's line as beat letters: "B·H".
    public static func label(_ pattern: [SymbolKind], inhaleExhale: Bool) -> String {
        pattern.map { BeatSymbol.symbol(for: $0, inhaleExhale: inhaleExhale).rawValue }.joined(separator: "·")
    }
}

// MARK: The beat clock

/// The steady beat: window 0, 1, 2… each `dwell` seconds long, never wrapping. Like `ScanCursor` it holds the open
/// window while a breath that started in it may still be forming, and remembers when each window was open, so a breath
/// is looked up at the moment it started, not when it was reported. Windows are half-open, `[from, to)`.
public struct BeatClock: Sendable, Equatable {
    public struct Window: Sendable, Equatable {
        public var index: Int
        public var from: Double
        /// When it closed; nil while open.
        public var to: Double?
    }

    public var dwell: Double
    public private(set) var windows: [Window]
    /// Where the open window's dwell counts from: when it opened, pushed on by holds.
    public private(set) var since: Double
    /// When the current hold began, if holding.
    public private(set) var heldAt: Double?
    private var updatedAt: Double

    public init(dwell: Double, now: Double, first index: Int = 0) {
        self.dwell = max(0.1, dwell)
        windows = [Window(index: index, from: now)]
        since = now
        updatedAt = now
    }

    /// The open window.
    public var open: Int { windows[windows.count - 1].index }

    /// Moves the beat on to `now`. While `hold` is set the open window stays open; once the hold ends it gets the rest
    /// of its dwell from where the hold began.
    public mutating func advance(to now: Double, hold: Bool) {
        guard now > updatedAt else { return }
        if hold {
            if heldAt == nil {
                advance(to: now, hold: false)
                heldAt = now
            }
            updatedAt = now
            return
        }
        if let held = heldAt {
            since += updatedAt - held
            heldAt = nil
        }
        while now - since >= dwell {
            since += dwell
            windows[windows.count - 1].to = since
            windows.append(Window(index: open + 1, from: since))
        }
        if windows.count > 64 { windows.removeFirst(windows.count - 64) }
        updatedAt = now
    }

    /// The window open at `time`, or nil before the first one (or in a gap an undo left). A time past the last update is
    /// worked out as if nothing held in between.
    public func window(at time: Double) -> Int? {
        if let last = windows.last, time >= last.from {
            guard heldAt == nil, time - since >= dwell else { return last.index }
            return last.index + Int(((time - since) / dwell).rounded(.down))
        }
        return windows.last(where: { $0.from <= time && time < ($0.to ?? .infinity) })?.index
    }

    /// When window `index` closed, if it has.
    public func closedAt(_ index: Int) -> Double? { windows.first(where: { $0.index == index })?.to }

    /// Seconds left in the open window (its full rest while holding).
    public func remaining(at now: Double) -> Double {
        let elapsed = heldAt.map { $0 - since } ?? (now - since)
        return max(0, dwell - elapsed)
    }

    /// How far through the open window, 0…1.
    public func fraction(at now: Double) -> Double { min(1, max(0, 1 - remaining(at: now) / dwell)) }

    /// Opens window `index` afresh at `now` (undo): later windows are forgotten, and times between are in no window.
    public mutating func restart(at index: Int, now: Double) {
        windows.removeAll { $0.index >= index }
        if !windows.isEmpty, windows[windows.count - 1].to == nil { windows[windows.count - 1].to = now }
        windows.append(Window(index: index, from: now))
        since = now
        heldAt = nil
        updatedAt = now
    }
}

// MARK: A round

/// One cross-off round's beats: the clock, the breaths each window caught, and the verdicts so far.
public struct CrossOffRound: Sendable, Equatable {
    public enum Arrival: Sendable, Equatable {
        case counted(window: Int)
        /// Its window already had its verdict.
        case late(window: Int)
        /// Before the round started (the tail of an earlier breath).
        case early
    }

    public internal(set) var clock: BeatClock
    /// When the round first opened, kept when the first beat waits for heart rate to settle (`relaxCrossOff`), so that
    /// wait has an end.
    public internal(set) var openedAt: Double
    /// After a window closes, how long a breath that started in it may still show up before its verdict.
    public var grace: Double
    /// Symbols (not counting neutral) that finish the round.
    public var needed: Int
    public let inhaleExhale: Bool
    /// Experimental: a trace this many breath thresholds under baseline is an exhale.
    public var exhaleLevel = 1.0
    /// Breaths that started in each window.
    public private(set) var breaths: [Int: Int] = [:]
    private var firstBreath: [Int: Double] = [:]
    private var firstExhale: [Int: Double] = [:]
    /// One verdict per window, in order (neutral included).
    public private(set) var judged: [BeatSymbol] = []
    /// Breaths dropped because their window already had its verdict.
    public private(set) var late = 0
    /// The window the last late breath began in.
    public private(set) var lastLateWindow: Int?

    public init(beat: Double, grace: Double, needed: Int, inhaleExhale: Bool, now: Double) {
        clock = BeatClock(dwell: beat, now: now)
        openedAt = now
        self.grace = max(0, grace)
        self.needed = max(1, needed)
        self.inhaleExhale = inhaleExhale
    }

    /// The symbols that count toward the code (neutral beats left out).
    public var input: [BeatSymbol] { judged.filter { $0 != .neutral } }

    /// The next window to judge.
    public var judging: Int { judged.count }

    public var isComplete: Bool { input.count >= needed }

    /// A breath that started (lookback taken off) at `time`; `exhale` marks a long press in experimental mode.
    public mutating func receive(at time: Double, exhale: Bool = false) -> Arrival {
        guard let window = clock.window(at: time) else { return .early }
        guard window >= judging else {
            late += 1
            lastLateWindow = window
            return .late(window: window)
        }
        if exhale {
            firstExhale[window] = min(firstExhale[window] ?? .infinity, time)
        } else {
            breaths[window, default: 0] += 1
            firstBreath[window] = min(firstBreath[window] ?? .infinity, time)
        }
        return .counted(window: window)
    }

    /// Moves the beat on. It holds only while a breath that started (`formingAt`, lookback taken off) in the open window
    /// may still be forming. `level` is the trace in breath thresholds at a (lookback-shifted) time, for the exhale guess.
    public mutating func advance(to now: Double, formingAt: Double?, level: (time: Double, value: Double)? = nil) {
        let holding = !isComplete && formingAt.flatMap { clock.window(at: $0) } == clock.open
        clock.advance(to: now, hold: holding)
        if inhaleExhale, let level, level.value <= -exhaleLevel, let window = clock.window(at: level.time),
           window >= judging {
            firstExhale[window] = min(firstExhale[window] ?? .infinity, level.time)
        }
    }

    /// Whether the next window can be judged: closed, its grace passed, and no breath that started in it still forming.
    public func ready(now: Double, formingAt: Double?) -> Bool {
        let window = judging
        guard !isComplete, let closed = clock.closedAt(window), now >= closed + grace else { return false }
        return formingAt.flatMap { clock.window(at: $0) } != window
    }

    /// The verdict for window `window`: breath / hold, or (experimental) inhale / exhale / neutral, earliest first.
    public func verdict(_ window: Int) -> BeatSymbol {
        if !inhaleExhale { return (breaths[window] ?? 0) > 0 ? .breath : .hold }
        switch (firstBreath[window], firstExhale[window]) {
        case let (breath?, exhale?): return breath <= exhale ? .inhale : .exhale
        case (_?, nil): return .inhale
        case (nil, _?): return .exhale
        case (nil, nil): return .neutral
        }
    }

    /// Judges the next window if it's ready.
    public mutating func judgeNext(now: Double, formingAt: Double?) -> BeatSymbol? {
        guard ready(now: now, formingAt: formingAt) else { return nil }
        let symbol = verdict(judging)
        judged.append(symbol)
        return symbol
    }

    /// Takes back the last symbol that counted (and any neutral beats after it), and opens its window again at `now`.
    /// False with nothing to take back.
    public mutating func undo(now: Double) -> Bool {
        guard let last = judged.lastIndex(where: { $0 != .neutral }) else { return false }
        judged.removeSubrange(last...)
        for window in breaths.keys where window >= last { breaths[window] = nil }
        for window in firstBreath.keys where window >= last { firstBreath[window] = nil }
        for window in firstExhale.keys where window >= last { firstExhale[window] = nil }
        clock.restart(at: last, now: now)
        return true
    }
}

/// One beat's verdict, as the screens report it.
public struct CrossOffVerdict: Sendable, Equatable {
    /// Counts up across the whole game, so a screen can tell new verdicts from ones it showed.
    public var serial: Int
    /// The beat in the code, from 0 (a neutral beat reports the beat it repeats).
    public var beat: Int
    public var symbol: BeatSymbol
    /// Breaths that started in the beat's window.
    public var breaths: Int
    public var crossedOff: [String]
    public var left: Int
}

// MARK: The game

extension WaveGame {
    /// Cross-off, once started: the round's beats.
    public var crossOff: CrossOffRound? { config.select == .crossoff && started ? beats : nil }

    /// Cross-off: the beat window open now and how far through it, for the screens.
    public func beatFraction(now: Double) -> Double? { crossOff?.clock.fraction(at: now) }
    public func beatRemaining(now: Double) -> Double? { crossOff?.clock.remaining(at: now) }

    /// The code beat the open window is for: the symbols that counted so far, plus windows closed but not yet judged.
    public var currentBeat: Int? {
        guard let round = crossOff else { return nil }
        return round.input.count + max(0, round.clock.open - round.judging)
    }

    /// Cross-off: the window a breath forming since `formingSince` would count for, if it's open or awaiting its
    /// verdict; nil otherwise. The code beat it maps to is `crossOffBeat(window:)`.
    public func crossOffReadingWindow(formingSince: Double?) -> Int? {
        guard let round = crossOff, !round.isComplete, let since = formingSince,
              let window = round.clock.window(at: since - timing.beatLookback), window >= round.judging,
              round.input.count + (window - round.judging) < round.needed else { return nil }
        return window
    }

    /// Cross-off: the code beat a window maps to (neutral beats don't advance the code).
    public func crossOffBeat(window: Int) -> Int? {
        guard let round = crossOff else { return nil }
        return round.input.count + max(0, window - round.judging)
    }

    /// Cross-off: the options a breath forming since `formingSince` would keep (their next symbol is B or I), from the
    /// moment it starts rising in an open or waiting window until it counts or drops out. Display only.
    public func crossOffReading(formingSince: Double?) -> Set<Int>? {
        guard replyMenu == nil || previewed == nil, let window = crossOffReadingWindow(formingSince: formingSince),
              let beat = crossOffBeat(window: window) else { return nil }
        return Set(remaining.filter { beat < choices[$0].pattern.count && choices[$0].pattern[beat] == .dot })
    }

    /// The breaths a round needs: its lines' length, plus one beat to answer a reply preview.
    var crossOffNeeded: Int { max(1, choices.first?.pattern.count ?? config.breathsPerWord) }

    mutating func resetBeats(now: Double) {
        beats = config.select == .crossoff && !choices.isEmpty
            ? CrossOffRound(beat: timing.beatSeconds, grace: timing.beatGrace, needed: crossOffNeeded,
                            inhaleExhale: config.inhaleExhale, now: now)
            : nil
    }

    /// A detected (or pressed) breath, once started: counted for the window it began in.
    mutating func receiveCrossOff(_ symbol: Symbol, at time: Double, startedAt: Double, exhale: Bool = false) -> [GameEvent] {
        lastActivity = max(lastActivity, time)
        guard !choices.isEmpty, var round = beats else { return [] }
        _ = round.receive(at: startedAt - timing.beatLookback, exhale: exhale)
        beats = round
        return []
    }

    /// The beat: holds while a breath that began in the open window may still be forming, then judges each window once
    /// its grace has passed, feeding B / I as a short breath and H / E as a long one through `receive`. A neutral beat
    /// repeats. `formingSince` is when the breath forming now began (detector candidate or key press); `level` is the
    /// trace in breath thresholds at a time, for the experimental exhale guess.
    mutating func tickCrossOff(now: Double, formingSince: Double?, level: (time: Double, value: Double)?) -> [GameEvent] {
        guard var round = beats, !choices.isEmpty else { return idleCheck(now: now) }
        round.clock.dwell = timing.beatSeconds
        round.grace = timing.beatGrace
        let formingAt = formingSince.map { $0 - timing.beatLookback }
        let shifted = level.map { (time: $0.time - timing.beatLookback, value: $0.value) }
        round.advance(to: now, formingAt: formingAt, level: shifted)
        beats = round
        var out: [GameEvent] = []
        while var round = beats, let symbol = round.judgeNext(now: now, formingAt: formingAt) {
            let window = round.judging - 1
            beats = round
            let beat = round.input.count - (symbol == .neutral ? 0 : 1)
            guard let kind = symbol.kind else {
                logVerdict(beat: beat, symbol: symbol, breaths: round.breaths[window] ?? 0, crossedOff: [], left: remaining.count)
                continue
            }
            let before = remaining
            let next = breaths + [kind]
            let crossed = before.filter { !choices[$0].pattern.starts(with: next) }.map { choices[$0].text }
            let allHold = round.input.allSatisfy { $0 == .hold }
            logVerdict(beat: beat, symbol: symbol, breaths: round.breaths[window] ?? 0, crossedOff: crossed,
                       left: before.count - crossed.count)
            feedingCrossOff = true
            let events = receive(Symbol(kind: kind), at: now)
            feedingCrossOff = false
            out += events
            if events.contains(where: { if case .picked = $0 { true } else { false } }) {
                // Sitting still picked the all-hold option: it speaks once, then the next word waits for a start.
                if allHold { started = false }
                break
            }
            if events.contains(where: { if case .preview = $0 { true } else { false } }) {
                // The next beat answers the preview: B says it, H goes back.
                beats?.needed = round.input.count + 1
            }
            if events.contains(where: { if case .replyBreath = $0 { true } else { false } }) {
                // Answered; the reply server takes it from here.
                break
            }
        }
        // A reply round waits on the reply server, which has its own timeouts.
        guard replyMenu == nil else { return out }
        return out + idleCheck(now: now)
    }

    private mutating func idleCheck(now: Double) -> [GameEvent] {
        guard now - lastActivity >= idleAfter else { return [] }
        started = false
        guard pickedSinceIdle else { return [.stopped] }
        pickedSinceIdle = false
        return [.idle]
    }

    private mutating func logVerdict(beat: Int, symbol: BeatSymbol, breaths: Int, crossedOff: [String], left: Int) {
        verdictSerial += 1
        verdicts.append(CrossOffVerdict(serial: verdictSerial, beat: beat, symbol: symbol, breaths: breaths,
                                        crossedOff: crossedOff, left: left))
        if verdicts.count > 16 { verdicts.removeFirst(verdicts.count - 16) }
    }

    /// Cross-off: right after a pick or start, heart rate may still be falling from the last breath; the first beat
    /// waits for "ready" instead of counting that tail as a hold.
    /// The wait is capped at `relaxLimit` seconds from the start. On the band of 2026-12-06 heart rate stayed over the
    /// low threshold for 20+ s after a deep breath, the round restarted at every tick, its beat never ran, and the
    /// breaths in that time were dropped as early.
    static let relaxLimit = 6.0

    mutating func relaxCrossOff(now: Double) {
        guard var round = beats, round.judged.isEmpty, round.clock.open == 0, round.breaths.isEmpty,
              now - round.openedAt < Self.relaxLimit else { return }
        let openedAt = round.openedAt
        round = CrossOffRound(beat: timing.beatSeconds, grace: timing.beatGrace, needed: round.needed,
                              inhaleExhale: config.inhaleExhale, now: now)
        round.openedAt = openedAt
        beats = round
    }

    /// Takes back the last beat: its crossed-off options come back, and the beat is open again. False at the first beat,
    /// before the start, or in a reply round (the reply server holds those breaths).
    public mutating func undoBeat(now: Double) -> Bool {
        guard config.select == .crossoff, started, replyMenu == nil, var round = beats, !breaths.isEmpty,
              round.undo(now: now) else { return false }
        breaths.removeLast()
        lastBreath = breaths.isEmpty ? nil : now
        lastActivity = max(lastActivity, now)
        beats = round
        return true
    }

    /// Clears the round's input and starts its beat over. False when there's nothing to clear, before the start, or in
    /// a reply round.
    public mutating func resetCrossOff(now: Double) -> Bool {
        guard config.select == .crossoff, started, replyMenu == nil, !choices.isEmpty else { return false }
        breaths = []
        lastBreath = nil
        lastActivity = max(lastActivity, now)
        resetBeats(now: now)
        return true
    }

    /// Shows the next page of options (the "Next words" button). False in a reply round or with only one page.
    public mutating func nextPage(now: Double) -> GameEvent? {
        guard replyMenu == nil, options.count > config.choiceCount else { return nil }
        return show(page: page + 1, now: now)
    }
}
