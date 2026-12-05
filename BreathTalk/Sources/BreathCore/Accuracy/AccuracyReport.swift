import Foundation

/// One breath the engine detected during a trial, with every measurement the classifier could have used, so saved runs
/// double as labelled dots and dashes for retuning the cutoff.
public struct AccuracyBreath: Sendable, Equatable, Codable {
    /// "." or "-", as classified.
    public var kind: String
    public var uncertain: Bool
    /// The value the classifier compared with its cutoff.
    public var measure: Double
    public var width: Double
    public var rise: Double
    public var climb: Double
    public var peak: Double
    public var start: Double
    public var end: Double
    /// What the prompt asked for at this position ("." or "-"), if the position was part of the target.
    public var expected: String?

    public init(_ symbol: Symbol, _ breath: BreathEvent, expected: SymbolKind?) {
        kind = String(symbol.kind.rawValue)
        uncertain = symbol.uncertain
        measure = symbol.measure
        width = breath.width
        rise = breath.rise
        climb = breath.climb
        peak = breath.peak
        start = breath.start
        end = breath.end
        self.expected = expected.map { String($0.rawValue) }
    }

    public var symbol: Symbol {
        Symbol(kind: SymbolKind(rawValue: kind.first ?? ".") ?? .dot, uncertain: uncertain, measure: measure)
    }
}

/// One prompted target and what the engine made of it.
public struct AccuracyTrial: Sendable, Equatable, Codable {
    public enum CloseReason: String, Sendable, Codable {
        /// The expected breaths arrived and a short quiet spell followed.
        case complete
        /// The product's letter gap passed with fewer breaths than expected.
        case letterGap
        /// No breath at all.
        case timeout
    }

    public var index: Int
    public var target: AccuracyTarget
    public var breaths: [AccuracyBreath]
    /// The breaths as classified, "-." etc.; empty when none came.
    public var typed: String
    /// The code after the decoder's uncertain-breath flips (`MorseDecoder.resolve`); `typed` when nothing valid.
    public var reading: String
    /// The letter the decoder read, if it read one.
    public var decoded: String?
    public var correct: Bool
    /// An uncertain breath was flipped to reach the letter.
    public var usedFlip: Bool
    public var closeReason: CloseReason
    public var promptedAt: Double
    public var firstBreathAt: Double?
    public var closedAt: Double
    /// From the prompt to the trial closing.
    public var seconds: Double
    /// Breaths that turned up after this trial closed but had started before the next prompt.
    public var strays: Int

    public init(index: Int, target: AccuracyTarget, breaths: [AccuracyBreath], closeReason: CloseReason,
                promptedAt: Double, closedAt: Double, maxFlips: Int = MorseDecoder.Config.heartRate.maxFlips) {
        self.index = index
        self.target = target
        self.breaths = breaths
        self.closeReason = closeReason
        self.promptedAt = promptedAt
        self.closedAt = closedAt
        seconds = closedAt - promptedAt
        firstBreathAt = breaths.first?.end
        strays = 0
        let symbols = breaths.map(\.symbol)
        typed = String(symbols.map(\.kind.rawValue))
        if symbols.isEmpty {
            reading = ""
            decoded = nil
        } else {
            switch MorseDecoder.resolve(symbols, maxFlips: maxFlips) {
            case .letter(let letter, _):
                decoded = String(letter)
                reading = MorseTable.code(for: letter) ?? typed
            case .command(let command):
                decoded = nil
                reading = command.code
            case .sos:
                decoded = nil
                reading = MorseTable.sos
            default:
                decoded = nil
                reading = typed
            }
        }
        correct = decoded == target.letter
        usedFlip = reading != typed
    }

    /// What it read as, for confusion tables: "dot", "dash", a letter, "none", or the code when it's no letter.
    public var readAs: String {
        if let decoded { return AccuracyTarget.name(letter: decoded) }
        return typed.isEmpty ? "none" : reading
    }
}

/// Per-breath errors from lining up what was read against what was asked.
public struct SymbolTally: Sendable, Equatable {
    public var matched = 0
    public var dotAsDash = 0
    public var dashAsDot = 0
    public var missed = 0
    public var extra = 0

    /// Lines the shorter code up against the longer one in the order that matches most breaths, so a missed first
    /// breath counts as missed rather than as a misread plus a miss.
    public static func align(expected: String, got: String) -> SymbolTally {
        let e = Array(expected), g = Array(got)
        let short = g.count <= e.count ? g : e
        let long = g.count <= e.count ? e : g
        var best: (matches: Int, picks: [Int])?
        for picks in combinations(long.count, short.count) {
            let matches = zip(short, picks.map { long[$0] }).filter { $0 == $1 }.count
            if matches > (best?.matches ?? -1) { best = (matches, picks) }
        }
        var tally = SymbolTally()
        for (s, index) in zip(short, best?.picks ?? []) {
            let (want, read) = g.count <= e.count ? (long[index], s) : (s, long[index])
            if want == read { tally.matched += 1 } else if want == "." { tally.dotAsDash += 1 } else { tally.dashAsDot += 1 }
        }
        if g.count < e.count { tally.missed = e.count - g.count } else { tally.extra = g.count - e.count }
        return tally
    }

    /// Every increasing choice of `k` indices out of `n`.
    static func combinations(_ n: Int, _ k: Int) -> [[Int]] {
        guard k > 0 else { return [[]] }
        guard k <= n else { return [] }
        var out: [[Int]] = []
        func pick(_ from: Int, _ chosen: [Int]) {
            if chosen.count == k { out.append(chosen); return }
            guard from < n else { return }
            for i in from..<n where n - i >= k - chosen.count { pick(i + 1, chosen + [i]) }
        }
        pick(0, [])
        return out
    }
}

/// One person's accuracy run.
public struct AccuracyReport: Sendable, Equatable, Codable {
    public static let currentVersion = 1

    public enum Source: String, Sendable, Codable {
        /// The band, through the Bridge app.
        case live
        /// Spacebar dry run.
        case keys
        /// The simulator.
        case sim
    }

    public struct Classifier: Sendable, Equatable, Codable {
        public var feature: String
        public var cutoff: Double

        public init(feature: String, cutoff: Double) {
            self.feature = feature
            self.cutoff = cutoff
        }
    }

    public struct Summary: Sendable, Equatable, Codable {
        public var correct = 0
        public var total = 0
        /// Targets read as the right letter, 0–100.
        public var percent = 0.0
        public var symbolsMatched = 0
        public var symbolsExpected = 0
        /// Individual breaths classified as the right kind (before any uncertain-breath flip), 0–100.
        public var symbolAccuracy = 0.0
        public var dotAsDash = 0
        public var dashAsDot = 0
        public var missedBreaths = 0
        public var extraBreaths = 0
        public var strays = 0
        /// Targets the decoder only got right by flipping an uncertain breath.
        public var flips = 0
        public var medianSecondsPerTarget: Double?
        /// Median seconds per target, by "dot", "dash" and "letter".
        public var secondsByType: [String: Double] = [:]
        /// All trial time over all expected breaths.
        public var secondsPerBreath: Double?
        /// Median time for a two-breath letter, such as a phrase-board pick (N "No").
        public var secondsPerBoardPick: Double?
        /// Projected time to spell a 5-letter word: 5 letters × about 2.5 breaths each, at `secondsPerBreath`.
        public var estSecondsPerWord: Double?
        /// What wrong targets read as: target name → reading → count.
        public var confusions: [String: [String: Int]] = [:]

        public init() {}

        public static let breathsPerFiveLetterWord = 12.5

        public static func compute(_ trials: [AccuracyTrial]) -> Summary {
            var s = Summary()
            s.total = trials.count
            s.correct = trials.filter(\.correct).count
            s.percent = s.total > 0 ? 100 * Double(s.correct) / Double(s.total) : 0
            for trial in trials {
                // Per-breath errors are the classifier's, before the decoder's flips rescue any: what retuning needs.
                let tally = SymbolTally.align(expected: trial.target.code, got: trial.typed)
                s.symbolsMatched += tally.matched
                s.symbolsExpected += trial.target.code.count
                s.dotAsDash += tally.dotAsDash
                s.dashAsDot += tally.dashAsDot
                s.missedBreaths += tally.missed
                s.extraBreaths += tally.extra
                s.strays += trial.strays
                if trial.correct, trial.usedFlip { s.flips += 1 }
                if !trial.correct { s.confusions[trial.target.label, default: [:]][trial.readAs, default: 0] += 1 }
            }
            s.symbolAccuracy = s.symbolsExpected > 0 ? 100 * Double(s.symbolsMatched) / Double(s.symbolsExpected) : 0
            s.medianSecondsPerTarget = RobustStats.median(trials.map(\.seconds))
            for kind in AccuracyTarget.Kind.allCases {
                if let median = RobustStats.median(trials.filter { $0.target.kind == kind }.map(\.seconds)) {
                    s.secondsByType[kind.rawValue] = median
                }
            }
            if s.symbolsExpected > 0 {
                let perBreath = trials.reduce(0) { $0 + $1.seconds } / Double(s.symbolsExpected)
                s.secondsPerBreath = perBreath
                s.estSecondsPerWord = perBreath * breathsPerFiveLetterWord
            }
            s.secondsPerBoardPick = s.secondsByType[AccuracyTarget.Kind.letter.rawValue]
            return s
        }

        /// The most common confusions, "dash→dot ×2", worst first.
        public func topConfusions(_ limit: Int = 3) -> [String] {
            typealias Entry = (target: String, read: String, count: Int)
            let entries: [Entry] = confusions.flatMap { target, reads in
                reads.map { Entry(target: target, read: $0.key, count: $0.value) }
            }
            let ranked = entries.sorted { a, b in
                a.count != b.count ? a.count > b.count : (a.target, a.read) < (b.target, b.read)
            }
            return ranked.prefix(limit).map { entry -> String in
                let times = entry.count > 1 ? " ×\(entry.count)" : ""
                return "\(entry.target)→\(entry.read)\(times)"
            }
        }
    }

    public var version = AccuracyReport.currentVersion
    /// First name or initials; stays in local files.
    public var person: String
    public var date: Date
    public var source: Source
    /// The heart-rate source asked for ("auto", "bbi", "hr", "ppg"), or "timed" for the spacebar.
    public var signal: String
    /// The source the detector ended up on, if one was chosen.
    public var activeSignal: String?
    public var classifier: Classifier
    public var decoderLetterGap: Double
    public var deckSeed: UInt64
    /// Targets in the deck.
    public var count: Int
    /// False when the run was stopped before every target was scored. Incomplete runs stay out of the team number.
    public var complete: Bool
    /// Simulator settings, for sim runs.
    public var noise: Double?
    public var missed: Double?
    /// The live session recording, for replaying or re-scoring.
    public var recording: String?
    public var trials: [AccuracyTrial]
    public var summary: Summary

    public init(person: String, date: Date, source: Source, signal: String, activeSignal: String?, classifier: Classifier,
                decoderLetterGap: Double, deckSeed: UInt64, count: Int, noise: Double? = nil, missed: Double? = nil,
                recording: String? = nil, trials: [AccuracyTrial]) {
        self.person = person
        self.date = date
        self.source = source
        self.signal = signal
        self.activeSignal = activeSignal
        self.classifier = classifier
        self.decoderLetterGap = decoderLetterGap
        self.deckSeed = deckSeed
        self.count = count
        complete = trials.count >= count
        self.noise = noise
        self.missed = missed
        self.recording = recording
        self.trials = trials
        summary = Summary.compute(trials)
    }
}
