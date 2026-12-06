import Foundation
import Testing
@testable import BreathCore

/// Shared with `breathcode/tests/test_offline_replies.py` (FIXTURES).
private let questionFixtures: [(question: String, options: [String], yesNo: Bool)] = [
    ("Do you want some water?", [], true),
    ("Would you like water or juice?", ["water", "juice"], false),
    ("Tea or coffee?", ["tea", "coffee"], false),
    ("Tea, coffee or milk?", ["tea", "coffee", "milk"], false),
    ("Are you in pain?", [], true),
    ("How are you feeling?", [], false),
]

@Suite struct HeardQuestionTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    @Test func sharedFixturesParse() throws {
        for fixture in questionFixtures {
            let heard = try #require(HeardQuestion(transcript: fixture.question, at: t0))
            #expect(heard.alternatives == fixture.options, "\(fixture.question)")
            #expect(heard.isYesNo == fixture.yesNo, "\(fixture.question)")
        }
    }

    @Test func anOfferIsNotAYesNoQuestion() throws {
        let heard = try #require(HeardQuestion(transcript: "Do you want water or juice?", at: t0))
        #expect(!heard.isYesNo)
        #expect(heard.alternatives == ["water", "juice"])
    }

    @Test func contentWordsSkipFunctionWords() throws {
        let heard = try #require(HeardQuestion(transcript: "Do you want some water?", at: t0))
        #expect(heard.contentWords == ["WATER"])
    }

    @Test func blankIsNothing() {
        #expect(HeardQuestion(transcript: nil, at: t0) == nil)
        #expect(HeardQuestion(transcript: "   ", at: t0) == nil)
    }

    @Test func freshForThreeMinutes() throws {
        let heard = try #require(HeardQuestion(transcript: "Tea or coffee?", at: t0))
        #expect(heard.isFresh(now: t0.addingTimeInterval(179)))
        #expect(!heard.isFresh(now: t0.addingTimeInterval(181)))
    }
}

@Suite struct ContextRankingTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    /// A vocabulary with some history, so the plain ranking has pairs, learned words and phrases to order.
    func used() -> Vocabulary {
        var v = Vocabulary()
        for sentence in [["i", "want", "my", "blanket"], ["i", "want", "my", "blanket"], ["i", "want", "more"], ["my", "back", "hurts"]] {
            var previous: String?
            for word in sentence {
                v.learnWord(word, previous: previous, now: t0)
                previous = word
            }
            v.learnSentence(sentence, now: t0)
        }
        return v
    }

    @Test func noContextRanksExactlyAsBefore() {
        for v in [Vocabulary(), used()] {
            for prefix in ["W", "WA", "I", "IN", "M", "B", "P", "TH", "H", "C"] {
                for previous in [nil, "i", "want", "my", "need"] as [String?] {
                    #expect(v.suggestions(prefix: prefix, previousWord: previous, now: t0)
                            == v.suggestions(prefix: prefix, previousWord: previous, now: t0, context: .none))
                }
            }
            for previous in [nil, "i", "want", "my", "need"] as [String?] {
                #expect(v.choices(after: previous, now: t0).map(\.text)
                        == v.choices(after: previous, now: t0, context: .none).map(\.text))
                if let previous {
                    #expect(v.nextWords(after: previous) == v.nextWords(after: previous, now: t0, context: .none))
                }
            }
        }
    }

    @Test func sentencesSaidBeforeLeadTheNextWord() {
        let v = used()
        let context = RankingContext(sentence: ["i", "want"])
        #expect(v.choices(after: "want", now: t0, context: context).first?.text == "my")
        #expect(v.nextWords(after: "want", now: t0, context: context).first?.text == "my")
    }

    @Test func offeredOptionsLeadEvenWhenUnknown() throws {
        let v = Vocabulary()
        let heard = try #require(HeardQuestion(transcript: "Would you like water or juice?", at: t0))
        let context = RankingContext(heard: heard)
        #expect(v.suggestions(prefix: "J", previousWord: nil, now: t0).allSatisfy { $0.text != "juice" })
        #expect(v.suggestions(prefix: "J", previousWord: nil, now: t0, context: context).first?.text == "juice")
        #expect(Array(v.choices(after: nil, now: t0, context: context).prefix(2).map(\.text)) == ["water", "juice"])
        // Not saved: the vocabulary itself never got "juice".
        #expect(!v.entries.contains { $0.text == "juice" })
    }

    @Test func yesAndNoLeadAYesNoQuestion() throws {
        var v = Vocabulary()
        // A learned phrase used a lot would otherwise outrank Yes and No.
        for _ in 0..<6 { v.learnSentence(["call", "my", "mom"], now: t0) }
        for _ in 0..<6 { v.learnPhraseUse("call my mom", now: t0) }
        let heard = try #require(HeardQuestion(transcript: "Are you in pain?", at: t0))
        #expect(v.choices(after: nil, now: t0).first?.text == "call my mom")
        #expect(Array(v.choices(after: nil, now: t0, context: RankingContext(heard: heard)).prefix(2).map(\.text))
                == ["Yes", "No"])
    }

    @Test func midSentenceWordsBeatPhrasesInMorse() {
        let v = Vocabulary()
        let plain = v.suggestions(prefix: "W", previousWord: "my", now: t0)
        #expect(plain.first?.text == "I need water")
        let ranked = v.suggestions(prefix: "W", previousWord: "my", now: t0, context: RankingContext(sentence: ["my"]))
        let water = ranked.firstIndex { $0.text == "water" }
        let phrase = ranked.firstIndex { $0.text == "I need water" }
        #expect(water != nil)
        #expect(phrase == nil || water! < phrase!)
    }

    @Test func aStaleQuestionStopsSteering() throws {
        let v = Vocabulary()
        let heard = try #require(HeardQuestion(transcript: "Tea or coffee?", at: t0))
        let context = RankingContext(heard: heard)
        let later = t0.addingTimeInterval(181)
        #expect(v.choices(after: nil, now: later, context: context).map(\.text) == v.choices(after: nil, now: later).map(\.text))
    }
}
