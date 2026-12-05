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
