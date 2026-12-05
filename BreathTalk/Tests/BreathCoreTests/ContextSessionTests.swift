import Foundation
import XCTest
@testable import BreathCore
final class ContextSessionTests: XCTestCase {
    func reply(_ event: String, _ phase: String, _ candidate: String? = nil, _ selected: String? = nil, id: String = "a", pattern: String = "") throws -> ReplyState {
        var obj: [String: Any] = ["event":event,"phase":phase,"menu_id":id,"pattern":pattern,"responses":[["code":"..","text":"Water"]]]
        obj["candidate"] = candidate; obj["selected"] = selected
        return try JSONDecoder().decode(ReplyState.self, from: JSONSerialization.data(withJSONObject: obj))
    }
    func testPreviewRequired() throws {
        var s = try XCTUnwrap(ContextSession(state: reply("state","ready")))
        XCTAssertEqual(s.receive(try reply("confirmed","completed",nil,"Water"), symbol:".",reliable:true), .end)
    }
    func testConfirmOnce() throws {
        var s = try XCTUnwrap(ContextSession(state: reply("state","ready")))
        XCTAssertEqual(s.receive(try reply("candidate_ready","confirm","Water"), symbol:".",reliable:true), .preview("Water"))
        XCTAssertEqual(s.receive(try reply("confirmed","completed",nil,"Water"), symbol:".",reliable:true), .speak("Water"))
        XCTAssertEqual(s.receive(try reply("confirmed","completed",nil,"Water"), symbol:".",reliable:true), .end)
    }
    func testUnreliableAndWrongMenu() throws {
        var s = try XCTUnwrap(ContextSession(state: reply("state","ready")))
        _ = s.receive(try reply("candidate_ready","confirm","Water"), symbol:".",reliable:true)
        XCTAssertEqual(s.receive(try reply("confirmed","completed",nil,"Water"),symbol:".",reliable:false),.end)
        XCTAssertEqual(s.receive(try reply("state","ready",id:"b"),symbol:".",reliable:true),.end)
    }
    func testRejectClearsPreview() throws {
        var s = try XCTUnwrap(ContextSession(state: reply("state","ready")))
        _ = s.receive(try reply("candidate_ready","confirm","Water"),symbol:".",reliable:true)
        XCTAssertEqual(s.receive(try reply("rejected","ready"),symbol:"-",reliable:true),.pending)
        XCTAssertEqual(s.receive(try reply("confirmed","completed",nil,"Water"),symbol:".",reliable:true),.end)
    }
    func testCannotArmInProgress() throws {
        XCTAssertNil(ContextSession(state: try reply("state","receiving",pattern:".")))
    }
}
