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
