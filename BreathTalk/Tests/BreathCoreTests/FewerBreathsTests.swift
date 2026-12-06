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
