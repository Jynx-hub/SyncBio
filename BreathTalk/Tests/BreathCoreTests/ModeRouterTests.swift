import XCTest
@testable import BreathCore
final class ModeRouterTests: XCTestCase {
    func testDefaultMorse() { XCTAssertEqual(ModeRouter().destination(), .morse) }
    func testOnlyArmAtCleanBoundary() {
        var r = ModeRouter()
        XCTAssertFalse(r.arm(menuID: "a", morseIdle: false, breathPending: false))
        XCTAssertFalse(r.arm(menuID: "a", morseIdle: true, breathPending: true))
        XCTAssertEqual(r.destination(), .morse)
        XCTAssertTrue(r.arm(menuID: "a", morseIdle: true, breathPending: false))
        XCTAssertEqual(r.destination(), .contextual("a"))
    }
    func testMenuCannotChangeMidSelection() {
        var r = ModeRouter(); XCTAssertTrue(r.arm(menuID: "a", morseIdle: true, breathPending: false))
        XCTAssertFalse(r.arm(menuID: "b", morseIdle: true, breathPending: false))
        r.end(menuID: "b"); XCTAssertEqual(r.destination(), .contextual("a"))
    }
    func testDrainAndResume() {
        var r = ModeRouter(); XCTAssertTrue(r.arm(menuID: "a", morseIdle: true, breathPending: false))
        r.end(menuID: "a"); XCTAssertEqual(r.destination(), .discard)
        XCTAssertFalse(r.resumeMorse(breathPending: true)); XCTAssertEqual(r.destination(), .discard)
        XCTAssertTrue(r.resumeMorse(breathPending: false)); XCTAssertEqual(r.destination(), .morse)
    }
    func testConfirmedOutputOnly() throws {
        let data = Data(#"{"event":"candidate_ready","phase":"confirm","menu_id":"a","pattern":"..","candidate":"Water","selected":null}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(ReplyState.self, from: data).confirmedText)
    }
    func testHTTPRoundTrip() async throws {
        guard let portText = ProcessInfo.processInfo.environment["BREATHCODE_TEST_PORT"], let port = UInt16(portText) else { throw XCTSkip("Set BREATHCODE_TEST_PORT to test a running offline server") }
        let client = BreathCodeClient(port: port)
        let menu = try await client.openOfflineMenu(["Water", "Juice", "No", "Other"])
        let id = try XCTUnwrap(menu.menu_id)
        var router = ModeRouter()
        XCTAssertTrue(router.arm(menuID: id, morseIdle: true, breathPending: false))
        XCTAssertEqual(router.destination(), .contextual(id))
        let first = try await client.feed(menuID: id, eventID: "1", symbol: ".", uncertain: false, signalOK: true)
        XCTAssertNil(first.confirmedText)
        let preview = try await client.feed(menuID: id, eventID: "2", symbol: ".", uncertain: false, signalOK: true)
        XCTAssertEqual(preview.candidate, "Water"); XCTAssertNil(preview.confirmedText)
        let result = try await client.feed(menuID: id, eventID: "3", symbol: ".", uncertain: false, signalOK: true)
        XCTAssertEqual(result.confirmedText, "Water")
        router.end(menuID: id); XCTAssertEqual(router.destination(), .discard)
        let repeated = try await client.feed(menuID: id, eventID: "3", symbol: ".", uncertain: false, signalOK: true)
        XCTAssertNil(repeated.confirmedText)
        XCTAssertTrue(router.resumeMorse(breathPending: false))
    }
}
