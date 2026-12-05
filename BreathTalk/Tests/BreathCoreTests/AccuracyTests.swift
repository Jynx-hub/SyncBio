import Foundation
import Testing
@testable import BreathCore

/// `breathtalk accuracy`: the deck, scoring, the trial windows, saving, and the simulator baseline.
@Suite struct AccuracyDeckTests {
    @Test func twentyTargetsKeepTheMix() {
        let deck = AccuracyDeck.make(count: 20, seed: 7)
        #expect(deck.count == 20)
        #expect(deck.filter { $0.kind == .dot }.count == 7)
        #expect(deck.filter { $0.kind == .dash }.count == 7)
        let letters = deck.filter { $0.kind == .letter }
        #expect(letters.count == 6)
        #expect(Set(letters.map(\.letter)) == ["I", "A", "N", "M"])
        #expect(letters.allSatisfy { $0.code.count == 2 })
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7, 8] as [UInt64])
    func neverThreeInARow(seed: UInt64) {
        #expect(!AccuracyDeck.hasLongRun(AccuracyDeck.make(count: 20, seed: seed)))
    }

    @Test func theSeedRepeatsTheDeck() {
        #expect(AccuracyDeck.make(count: 20, seed: 3) == AccuracyDeck.make(count: 20, seed: 3))
        #expect(AccuracyDeck.make(count: 20, seed: 3) != AccuracyDeck.make(count: 20, seed: 4))
    }

    @Test func otherCountsKeepTheProportions() {
        let deck = AccuracyDeck.make(count: 10, seed: 1)
        #expect(deck.count == 10)
        #expect(deck.filter { $0.kind == .letter }.count == 2)
        #expect(AccuracyDeck.make(count: 0, seed: 1).count == 1)
    }

    @Test func theScriptParsesForTheSimulator() throws {
        let deck = [AccuracyTarget(letter: "E")!, AccuracyTarget(letter: "N")!, AccuracyTarget(letter: "T")!]
        let script = AccuracyDeck.script(for: deck)
        #expect(script == "[.][-.][-]")
        #expect(try BreathScript.parse(script).count == 3)
    }

    @Test func targetsNameThemselves() {
        #expect(AccuracyTarget(letter: "E")!.label == "dot")
        #expect(AccuracyTarget(letter: "t")!.label == "dash")
        #expect(AccuracyTarget(letter: "A")!.label == "A")
        #expect(AccuracyTarget.draw(".-") == "· –")
    }
}

/// Scoring a trial and summing a run.
@Suite struct AccuracyScoringTests {
    static func breath(_ kind: SymbolKind, uncertain: Bool = false, at start: Double = 0, expected: SymbolKind? = nil) -> AccuracyBreath {
        let held = kind == .dot ? 1.5 : 5.5
        return AccuracyBreath(Symbol(kind: kind, uncertain: uncertain, measure: held), .direct(start: start, end: start + held),
                              expected: expected)
    }

    static func trial(_ letter: Character, _ kinds: [SymbolKind], uncertain: Set<Int> = [], seconds: Double = 10,
                      index: Int = 0) -> AccuracyTrial {
        let breaths = kinds.enumerated().map { breath($1, uncertain: uncertain.contains($0)) }
        return AccuracyTrial(index: index, target: AccuracyTarget(letter: letter)!, breaths: breaths,
                             closeReason: kinds.isEmpty ? .timeout : .complete, promptedAt: 0, closedAt: seconds)
    }

    @Test func aRightLetterScores() {
        let t = Self.trial("A", [.dot, .dash])
        #expect(t.correct && t.decoded == "A" && t.typed == ".-" && !t.usedFlip)
    }

    @Test func aWrongLetterReadsAsWhatItWas() {
        let t = Self.trial("A", [.dash, .dot])
        #expect(!t.correct)
        #expect(t.readAs == "N")
    }

    @Test func noBreathReadsAsNone() {
        let t = Self.trial("E", [])
        #expect(!t.correct && t.readAs == "none" && t.typed.isEmpty)
    }

    @Test func aValidReadingIsNotFlipped() {
        // An uncertain dash on a dot target is still T as typed, and the decoder only flips when the typed code is no letter.
        let t = Self.trial("E", [.dash], uncertain: [0])
        #expect(!t.correct && t.decoded == "T" && !t.usedFlip)
    }

    @Test func noLetterReadsAsItsCode() {
        // "-..---" is no letter, and flipping its one uncertain breath ("-.----") isn't either.
        let t = AccuracyTrial(index: 0, target: AccuracyTarget(letter: "N")!,
                              breaths: [Self.breath(.dash), Self.breath(.dot), Self.breath(.dot, uncertain: true),
                                        Self.breath(.dash), Self.breath(.dash), Self.breath(.dash)],
                              closeReason: .complete, promptedAt: 0, closedAt: 10)
        #expect(t.decoded == nil && t.readAs == "-..---")
    }

    @Test func flippingAnUncertainBreathCanReachTheLetter() {
        // "---.-" is no letter; flipping its uncertain last breath gives "---..", which is 8.
        let t = AccuracyTrial(index: 0, target: AccuracyTarget(letter: "8")!,
                              breaths: [Self.breath(.dash), Self.breath(.dash), Self.breath(.dash), Self.breath(.dot),
                                        Self.breath(.dash, uncertain: true)],
                              closeReason: .complete, promptedAt: 0, closedAt: 10)
        #expect(t.typed == "---.-")
        #expect(t.correct && t.usedFlip && t.reading == "---..")
    }

    @Test func alignmentCountsAMissedFirstBreathAsMissed() {
        #expect(SymbolTally.align(expected: ".-", got: "-") == SymbolTally(matched: 1, missed: 1))
        #expect(SymbolTally.align(expected: "-", got: ".") == SymbolTally(dashAsDot: 1))
        #expect(SymbolTally.align(expected: ".", got: "-") == SymbolTally(dotAsDash: 1))
        #expect(SymbolTally.align(expected: "-", got: "-.") == SymbolTally(matched: 1, extra: 1))
        #expect(SymbolTally.align(expected: "--", got: "") == SymbolTally(missed: 2))
        #expect(SymbolTally.align(expected: "-.", got: ".-") == SymbolTally(dotAsDash: 1, dashAsDot: 1))
    }

    @Test func theSummaryAddsUp() {
        let trials = [
            Self.trial("E", [.dot], seconds: 8),
            Self.trial("E", [.dash], seconds: 9),          // dot read as dash
            Self.trial("T", [.dash], seconds: 12),
            Self.trial("T", [.dot], seconds: 14),          // dash read as dot
            Self.trial("A", [.dot, .dash], seconds: 20),
            Self.trial("N", [.dot], seconds: 24),          // missed the dash; the dot reads as E
            Self.trial("M", [], seconds: 40),              // nothing
        ]
        let s = AccuracyReport.Summary.compute(trials)
        #expect(s.total == 7 && s.correct == 3)
        #expect(abs(s.percent - 300.0 / 7) < 1e-9)
        #expect(s.symbolsExpected == 10)
        #expect(s.symbolsMatched == 5)
        #expect(s.dotAsDash == 1 && s.dashAsDot == 1)
        #expect(s.missedBreaths == 3 && s.extraBreaths == 0)
        #expect(s.secondsByType["dot"] == 8.5)
        #expect(s.secondsByType["dash"] == 13)
        #expect(s.secondsByType["letter"] == 24)
        #expect(s.secondsPerBoardPick == 24)
        #expect(s.medianSecondsPerTarget == 14)
        #expect(s.secondsPerBreath == 12.7)
        #expect(abs((s.estSecondsPerWord ?? 0) - 12.7 * 12.5) < 1e-9)
        #expect(s.confusions == ["dot": ["dash": 1], "dash": ["dot": 1], "N": ["dot": 1], "M": ["none": 1]])
        #expect(s.topConfusions(2) == ["M→none", "N→dot"])
    }

    @Test func aReportIsCompleteOnlyWithEveryTarget() {
        let classifier = AccuracyReport.Classifier(feature: "width", cutoff: 3.5)
        let full = AccuracyReport(person: "T", date: Date(), source: .keys, signal: "timed", activeSignal: nil, classifier: classifier,
                                  decoderLetterGap: 5, deckSeed: 1, count: 2, trials: [Self.trial("E", [.dot]), Self.trial("T", [.dash])])
        let part = AccuracyReport(person: "T", date: Date(), source: .keys, signal: "timed", activeSignal: nil, classifier: classifier,
                                  decoderLetterGap: 5, deckSeed: 1, count: 2, trials: [Self.trial("E", [.dot])])
        #expect(full.complete && full.summary.percent == 100)
        #expect(!part.complete)
    }
}

/// The trial windows, driven by spacebar breaths so every timing is exact (`Config.directInput`: 5 s letter gap).
@Suite struct AccuracySessionTests {
    /// Breaths at given start times and hold lengths, then ticks every 0.1 s up to `until`.
    final class Driver {
        let session: AccuracySession
        var events: [AccuracyEvent] = []
        var time = 0.0

        init(_ letters: [Character], config: AccuracySession.Config = Driver.directConfig) {
            let engine = BreathTalkEngine(config: .directInput, composer: Composer(store: InMemoryVocabularyStore()))
            session = AccuracySession(deck: letters.compactMap(AccuracyTarget.init(letter:)), engine: engine, config: config)
            events += session.handle(.tick(0))
        }

        static var directConfig: AccuracySession.Config {
            var config = AccuracySession.Config()
            config.waitForSettle = false
            return config
        }

        func tick(until end: Double) {
            while time < end - 1e-9 {
                time += 0.1
                events += session.handle(.tick(time))
            }
        }

        /// Waits until `start`, then holds a breath for `held` seconds.
        func breathe(at start: Double, held: Double) {
            tick(until: start)
            events += session.handle(.activity(true, at: start))
            tick(until: start + held)
            events += session.handle(.breath(.direct(start: start, end: start + held)))
        }

        func dot(at start: Double) { breathe(at: start, held: 1.5) }
        func dash(at start: Double) { breathe(at: start, held: 5.5) }

        var trials: [AccuracyTrial] { session.trials }
    }

    @Test func aPerfectLetterClosesOnTheFastPath() {
        let d = Driver(["A", "E"])
        #expect(d.events.first == .warmedUp)
        d.dot(at: 1)
        d.dash(at: 4)
        d.tick(until: 13)
        let a = d.trials[0]
        #expect(a.correct && a.closeReason == .complete)
        #expect(abs(a.closedAt - 12) < 0.11)      // dash ends at 9.5, then 2.5 s of quiet
        #expect(a.breaths.map(\.expected) == [".", "-"])
        #expect(d.session.current?.letter == "E")
        #expect(d.session.promptedAt == a.closedAt)
    }

    @Test func aDashBreathedAsADotIsWrongAndRecorded() {
        let d = Driver(["T"])
        d.dot(at: 1)
        d.tick(until: 6)
        #expect(d.session.isFinished)
        #expect(!d.trials[0].correct)
        #expect(d.trials[0].readAs == "dot")
        #expect(d.events.last == .finished)
        let summary = AccuracyReport.Summary.compute(d.trials)
        #expect(summary.dashAsDot == 1 && summary.confusions == ["dash": ["dot": 1]])
    }

    @Test func aMissingSecondBreathClosesOnTheLetterGap() {
        let d = Driver(["N"])
        d.dash(at: 1)
        d.tick(until: 13)
        let n = d.trials[0]
        #expect(n.closeReason == .letterGap && !n.correct && n.decoded == "T")
        #expect(abs(n.closedAt - 11.5) < 0.11)    // dash ends at 6.5, then the 5 s letter gap
    }

    @Test func noBreathTimesOut() {
        var config = Driver.directConfig
        config.noBreathTimeout = 10
        let d = Driver(["E", "T"], config: config)
        d.tick(until: 11)
        #expect(d.trials.first?.closeReason == .timeout)
        #expect(d.trials.first?.readAs == "none")
        #expect(d.session.current?.letter == "T")
    }

    @Test func anExtraBreathInsideTheSettleCountsAsExtra() {
        let d = Driver(["E"])
        d.dot(at: 1)          // ends 2.5
        d.dot(at: 4)          // starts before the 2.5 s settle runs out
        d.tick(until: 9)
        let e = d.trials[0]
        #expect(e.typed == ".." && !e.correct && e.decoded == "I")
        #expect(AccuracyReport.Summary.compute(d.trials).extraBreaths == 1)
    }

    @Test func aBreathStartedBeforeThePromptIsAStray() {
        let d = Driver(["E", "E"])
        d.dot(at: 1)                      // ends 2.5; trial 0 closes at 5.0 and trial 1 is prompted
        // A breath that started at 4.5, before the prompt, and only ends after it.
        d.tick(until: 4.5)
        d.events += d.session.handle(.activity(true, at: 4.5))
        d.tick(until: 6)
        #expect(d.trials.isEmpty)          // still forming, so trial 0 waits
        d.events += d.session.handle(.breath(.direct(start: 4.5, end: 6)))
        // Trial 0 now has two breaths ("..", read as I): a breath that starts inside the trial belongs to it.
        d.tick(until: 9)
        #expect(d.trials.count == 1)
        #expect(d.trials[0].typed == "..")
        // The next prompt came at 8.5; a breath reported now that started at 8.0 is the last trial's tail.
        d.events += d.session.handle(.breath(.direct(start: 8.0, end: 9.1)))
        #expect(d.trials[0].strays == 1)
        #expect(d.session.breaths.isEmpty)
        #expect(d.events.contains { if case .stray = $0 { true } else { false } })
    }

    @Test func cuesFollowTheTrial() {
        let d = Driver(["A"])
        guard case .ready(.dot, 0, 2, _) = d.session.cue() else { Issue.record("\(d.session.cue())"); return }
        d.tick(until: 1)
        d.events += d.session.handle(.activity(true, at: 1))
        d.tick(until: 2)
        guard case .forming(let seconds) = d.session.cue(), abs(seconds - 1) < 0.11 else { Issue.record("\(d.session.cue())"); return }
        d.events += d.session.handle(.breath(.direct(start: 1, end: 2.5)))
        guard case .ready(.dash, 1, 2, let closesIn) = d.session.cue(), abs(closesIn - 5) < 0.11 else {
            Issue.record("\(d.session.cue())"); return
        }
        d.dash(at: 4)
        guard case .closing(let remaining) = d.session.cue(), remaining > 2 else { Issue.record("\(d.session.cue())"); return }
        d.tick(until: 13)
        #expect(d.session.cue() == .finished)
    }

    @Test func detectedInputWaitsForTheDetectorToSettle() {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        let session = AccuracySession(deck: [AccuracyTarget(letter: "E")!], engine: engine)
        var t = 0.0
        var events: [AccuracyEvent] = []
        while t < 25 {
            t += 0.8
            events += session.handle(.sample(.bbi(time: t, ms: 800)))
        }
        #expect(events.isEmpty)
        guard case .settling(let progress) = session.cue() else { Issue.record("\(session.cue())"); return }
        #expect(progress > 0.5 && progress < 1)
        while t < 45 {
            t += 0.8
            events += session.handle(.sample(.bbi(time: t, ms: 800)))
        }
        #expect(events.first == .warmedUp)
    }
}

/// Saving runs and the team table.
@Suite struct AccuracyStoreTests {
    static func report(_ person: String, source: AccuracyReport.Source = .live, correct: Int, of total: Int, count: Int? = nil,
                       minutesAgo: Double = 0) -> AccuracyReport {
        let trials = (0..<total).map { i in
            AccuracyScoringTests.trial(i < correct ? "E" : "T", [.dot], seconds: 10, index: i)
        }
        return AccuracyReport(person: person, date: Date(timeIntervalSince1970: 1_800_000_000 - minutesAgo * 60), source: source,
                              signal: "auto", activeSignal: "bbi", classifier: .init(feature: "inhale", cutoff: 2.25),
                              decoderLetterGap: 7, deckSeed: 42, count: count ?? total, trials: trials)
    }

    static func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("accuracy-tests-\(UUID().uuidString)")
    }

    @Test func aRunRoundTrips() throws {
        let dir = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let report = Self.report("Ryan", correct: 3, of: 4)
        let url = try AccuracyStore.save(report, in: dir)
        #expect(url.lastPathComponent.hasPrefix("ryan-") && url.pathExtension == "json")
        let (loaded, skipped) = AccuracyStore.loadAll(in: dir)
        #expect(skipped.isEmpty)
        #expect(loaded == [report])
    }

    @Test func badFilesAreSkipped() throws {
        let dir = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        try AccuracyStore.save(Self.report("A", correct: 1, of: 1), in: dir)
        try Data("{ not json".utf8).write(to: dir.appendingPathComponent("broken.json"))
        var future = Self.report("B", correct: 1, of: 1)
        future.version = AccuracyReport.currentVersion + 1
        try AccuracyStore.write(future, to: dir.appendingPathComponent("future.json"))
        let (loaded, skipped) = AccuracyStore.loadAll(in: dir)
        #expect(loaded.map(\.person) == ["A"])
        #expect(skipped.sorted() == ["broken.json", "future.json"])
    }

    @Test func namesAreSafeForFiles() {
        #expect(AccuracyStore.safeName("Ana María") == "anamaría")
        #expect(AccuracyStore.safeName("../x") == "x")
        #expect(AccuracyStore.safeName("  ") == "anon")
    }

    @Test func theTeamPoolsCompleteLiveRunsOnly() {
        let reports = [
            Self.report("Ryan", correct: 17, of: 20, minutesAgo: 30),
            Self.report("steven", correct: 15, of: 20, minutesAgo: 20),
            Self.report("Steven", correct: 19, of: 20, minutesAgo: 10),
            Self.report("Kim", correct: 5, of: 7, count: 20, minutesAgo: 5),     // stopped early
            Self.report("Kim", source: .keys, correct: 20, of: 20),
            Self.report("sim", source: .sim, correct: 20, of: 20),
        ]
        let team = AccuracySummary.team(reports)
        #expect(team == AccuracySummary.Team(correct: 51, total: 60, people: 2, runs: 3))
        #expect(AccuracySummary.teamLine(team!) == "Team (live): 85% (51/60 prompted symbols) across 2 people, 3 runs")
        #expect(AccuracySummary.team([Self.report("Kim", source: .keys, correct: 1, of: 1)]) == nil)
    }

    @Test func theTableHasARowPerRun() throws {
        let dir = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        try AccuracyStore.save(Self.report("Ryan", correct: 3, of: 4, minutesAgo: 10), in: dir)
        try AccuracyStore.save(Self.report("Kim", correct: 1, of: 2, count: 20), in: dir)
        let (url, _) = try AccuracyStore.writeSummary(in: dir)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("**Team (live): 75% (3/4 prompted symbols) across 1 person, 1 run**"))
        let rows = text.split(separator: "\n").filter { $0.hasPrefix("| ") && !$0.hasPrefix("| person") }
        #expect(rows.count == 2)
        #expect(rows[0].hasPrefix("| Ryan |") && rows[0].contains("| live | auto→bbi | 4 | 75% (3/4) | 75% | 10.0 | – | dash→dot |"))
        #expect(rows[1].contains("| 2/20 (stopped) |"))
    }
}

/// The same scoring on simulated people (kept short: a few small decks).
@Suite struct AccuracySimulationTests {
    @Test(arguments: [1, 2, 3] as [UInt64])
    func aCleanSignalScoresEveryTarget(seed: UInt64) throws {
        var physiology = SyntheticPhysiology.Config()
        physiology.noise = 0
        let run = try AccuracyBaseline.simulate(count: 6, seed: seed, physiology: physiology)
        #expect(run.trials.count == 6)
        #expect(run.trials.filter(\.correct).count == 6, "\(run.trials.map { "\($0.target.code)→\($0.typed)" })")
        #expect(run.trials.allSatisfy { $0.closeReason == .complete && $0.strays == 0 })
    }

    @Test func typicalNoiseStillScoresMost() throws {
        let run = try AccuracyBaseline.simulate(count: 6, seed: 1, physiology: SyntheticPhysiology.Config())
        #expect(run.trials.count == 6)
        #expect(run.trials.filter(\.correct).count >= 4)
    }

    @Test func aBaselineCellReportsSaneNumbers() throws {
        let baseline = try AccuracyBaseline.run(noises: [1], missed: [0.02], seeds: 2, count: 6)
        let cell = try #require(baseline.cells.first)
        #expect(baseline.cells.count == 1 && baseline.typical == cell)
        #expect(cell.runs == 2 && cell.summary.total == 12)
        #expect((0...100).contains(cell.summary.percent))
        #expect((cell.summary.medianSecondsPerTarget ?? 0) > 3)
        #expect(cell.secondsPerRun > 30)
        let table = AccuracySummary.baselineTable(baseline)
        #expect(table.count == 2 && table[1].hasPrefix("  1.0      2%"))
    }

    @Test func theSummaryShowsTheLatestBaseline() throws {
        let dir = AccuracyStoreTests.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cell = AccuracyBaselineReport.Cell(noise: 1, missed: 0.02, runs: 1, summary: .init(), secondsPerRun: 120)
        try AccuracyStore.save(AccuracyBaselineReport(date: Date(timeIntervalSince1970: 1_800_000_000), signal: "auto", count: 20,
                                                      seeds: 10, cells: [cell]), in: dir)
        var newer = cell
        newer.summary.percent = 90
        try AccuracyStore.save(AccuracyBaselineReport(date: Date(timeIntervalSince1970: 1_800_000_600), signal: "auto", count: 20,
                                                      seeds: 10, cells: [newer]), in: dir)
        #expect(AccuracyStore.loadAll(in: dir).reports.isEmpty)
        let text = try String(contentsOf: try AccuracyStore.writeSummary(in: dir).url, encoding: .utf8)
        #expect(text.contains("## Simulator baseline (auto"))
        #expect(text.contains("Typical noise (1.0, 2% missed beats): 90% correct."))
    }
}

/// Fixes from review: big decks, strays, names, and per-breath stats before flips.
@Suite struct AccuracyEdgeTests {
    @Test(arguments: [1, 2, 3, 4, 5] as [UInt64])
    func aHundredTargetsStillNeverRepeatThree(seed: UInt64) {
        let deck = AccuracyDeck.make(count: 100, seed: seed)
        #expect(deck.count == 100)
        #expect(!AccuracyDeck.hasLongRun(deck))
    }

    @Test func breathStatsCountTheClassifierNotTheFlip() {
        // "---.-" typed, rescued to 8 ("---..") by flipping the uncertain last breath: correct letter, one breath misread.
        let t = AccuracyTrial(index: 0, target: AccuracyTarget(letter: "8")!,
                              breaths: [AccuracyScoringTests.breath(.dash), AccuracyScoringTests.breath(.dash),
                                        AccuracyScoringTests.breath(.dash), AccuracyScoringTests.breath(.dot),
                                        AccuracyScoringTests.breath(.dash, uncertain: true)],
                              closeReason: .complete, promptedAt: 0, closedAt: 10)
        let s = AccuracyReport.Summary.compute([t])
        #expect(s.correct == 1 && s.flips == 1)
        #expect(s.symbolsMatched == 4 && s.dotAsDash == 1)
    }

    @Test func aStrayCountsOnTheTrialItStartedIn() {
        let d = AccuracySessionTests.Driver(["E", "E", "E"])
        d.dot(at: 1)                        // trial 0 closes at 5.0
        d.dot(at: 6)                        // trial 1: ends 7.5, closes at 10.0
        d.tick(until: 11)
        #expect(d.trials.count == 2)
        // Reported now, started at 4.0: inside trial 0's window, not trial 1's.
        d.events += d.session.handle(.breath(.direct(start: 4.0, end: 11.1)))
        #expect(d.trials[0].strays == 1 && d.trials[1].strays == 0)
        // Started before the first prompt: warm-up breathing, counted nowhere.
        d.events += d.session.handle(.breath(.direct(start: -1, end: 11.2)))
        #expect(d.trials.map(\.strays) == [1, 0])
    }

    @Test func aNameCantPassForABaseline() {
        let name = AccuracyStore.fileName(person: "sim-baseline-joe", date: Date())
        #expect(name.hasPrefix("run-sim-baseline-joe-"))
    }

    @Test func theBaselineTableLinesUp() {
        var summary = AccuracyReport.Summary()
        summary.medianSecondsPerTarget = 19.5
        let baseline = AccuracyBaselineReport(date: Date(), signal: "auto", count: 20, seeds: 1, cells: [
            .init(noise: 1, missed: 0.02, runs: 1, summary: summary, secondsPerRun: 400),
            .init(noise: 2, missed: 0, runs: 1, summary: .init(), secondsPerRun: 400),
        ])
        let rows = AccuracySummary.baselineTable(baseline)
        let header = rows[0]
        let column = header.range(of: "s/target")!.upperBound.utf16Offset(in: header)
        for row in rows.dropFirst() {
            let cellEnd = row.index(row.startIndex, offsetBy: column)
            #expect(row[..<cellEnd].hasSuffix("19.5") || row[..<cellEnd].hasSuffix("–"), "\(row)")
        }
    }
}
