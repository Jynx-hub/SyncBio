import Foundation
import XCTest
@testable import BreathCore

/// The phone reads the reply server's `/hear` answer (shape pinned by breathcode/tests/test_conversation.py).
final class ConversationWireTests: XCTestCase {
    static let fixture = """
    {"exchange_id":"9f2c","menu_id":"4be1","transcript":"Do you want water or juice?","heard":true,
     "input":"audio","source":"rules","ai_pending":true,"breath_pick":true,
     "phase":"ready","pattern":"","candidate":null,"picked":null,"error":null,
     "cards":[{"slot":1,"code":"..","text":"Water, please.","source":"rules"},
              {"slot":2,"code":".-","text":"Juice, please.","source":"rules"},
              {"slot":3,"code":"-.","text":"Neither, thank you.","source":"rules"},
              {"slot":4,"code":"--","text":"Something else.","source":"rules"}],
     "responses":[{"code":"..","text":"Water, please."}],
     "notice":"Audio is sent to OpenAI on the Mac for transcription."}
    """

    func decode(_ json: String) throws -> ConversationExchange {
        try JSONDecoder().decode(ConversationExchange.self, from: Data(json.utf8))
    }

    func testDecodesTheHearAnswer() throws {
        let ex = try decode(Self.fixture)
        XCTAssertEqual(ex.exchangeID, "9f2c")
        XCTAssertEqual(ex.menuID, "4be1")
        XCTAssertEqual(ex.aiPending, true)
        XCTAssertEqual(ex.breathPick, true)
        XCTAssertNil(ex.picked)
        XCTAssertEqual(ex.cards?.map(\.code), ["..", ".-", "-.", "--"])
        XCTAssertEqual(ex.cards?.first?.text, "Water, please.")
        XCTAssertEqual(ex.notice, "Audio is sent to OpenAI on the Mac for transcription.")
    }

    func testMenuStateArmsAContextSession() throws {
        let ex = try decode(Self.fixture)
        let state = try XCTUnwrap(ex.menuState)
        XCTAssertEqual(state.menu_id, "4be1")
        XCTAssertEqual(state.responses?.count, 4)
        var session = try XCTUnwrap(ContextSession(state: state))
        let preview = ReplyState(event: "candidate_ready", phase: "confirm", menu_id: "4be1", pattern: "..",
                                 candidate: "Water, please.")
        XCTAssertEqual(session.receive(preview, symbol: ".", reliable: true), .preview("Water, please."))
        let confirmed = ReplyState(event: "confirmed", phase: "completed", menu_id: "4be1", pattern: "..",
                                   selected: "Water, please.")
        XCTAssertEqual(session.receive(confirmed, symbol: ".", reliable: true), .speak("Water, please."))
    }

    func testPickedAndTapOnlyAnswers() throws {
        let json = """
        {"exchange_id":"a","menu_id":null,"heard":false,"transcript":null,"error":"transcription unavailable",
         "picked":{"slot":2,"code":".-","text":"I need water.","source":"rules","via":"tap"},
         "cards":[{"slot":1,"code":"..","text":"Please repeat.","source":"rules"}]}
        """
        let ex = try decode(json)
        XCTAssertNil(ex.menuState, "no menu: tap only")
        XCTAssertEqual(ex.picked?.via, "tap")
        XCTAssertEqual(ex.error, "transcription unavailable")
        XCTAssertNil(try decode(#"{"exchange_id":null}"#).exchangeID)
    }

    func testCodeGlyphs() {
        XCTAssertEqual(ConversationExchange.codeGlyphs(".."), "• •")
        XCTAssertEqual(ConversationExchange.codeGlyphs(".-"), "• —")
        XCTAssertEqual(ConversationExchange.codeGlyphs("-."), "— •")
        XCTAssertEqual(ConversationExchange.codeGlyphs("--"), "— —")
    }
}
