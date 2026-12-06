import XCTest

/// One whole session as the patient lives it, on the simulator with a simulated band (`-fakeBand YES`, see
/// FakeBand.swift) and the real reply server on this Mac (127.0.0.1:8765):
///
/// 1. Bridge: the band checklist goes green (paired, worn, reading breaths).
/// 2. Calibrate: big breaths on cue, and the level is saved (or the failure is shown with its actions).
/// 3. Game: cross-off by breath to a target word; it is spoken into "You said".
/// 4. Conversation: the caregiver's question is typed, reply cards come back, the patient breathes a target reply.
///
/// `scripts/e2e.sh` runs it many times with different seeds, noise, targets and questions, passed in through
/// `TEST_RUNNER_E2E_*` environment variables (xcodebuild strips the prefix).
final class BridgeFlowUITests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    /// The Conversation round's card texts, which the Game behind it offers too.
    private var replyTexts: [String] = []

    func testPatientSession() throws {
        let seed = env["E2E_SEED"] ?? "1"
        let noise = env["E2E_NOISE"] ?? "1"
        let target = env["E2E_GAME_TARGET"] ?? "Yes"
        let replyIndex = Int(env["E2E_REPLY_INDEX"] ?? "0") ?? 0
        let question = env["E2E_QUESTION"] ?? "Would you like water or juice?"
        let stages = Set((env["E2E_STAGES"] ?? "bridge,calibrate,game,conversation").split(separator: ",").map(String.init))
        let server = env["E2E_SERVER"] ?? "127.0.0.1:8765"

        app = XCUIApplication()
        app.launchArguments = [
            "-fakeBand", "YES", "-fakeSeed", seed, "-fakeNoise", noise,
            "-fakeGameTarget", target, "-fakeReplyIndex", String(replyIndex),
            "-conversationServer", server, "-conversationPickMode", "Breath / hold",
            "-tab", "bridge",
        ]
        app.launch()
        record("config", "seed=\(seed) noise=\(noise) target=\(target) reply=\(replyIndex) q=\(question)")

        if stages.contains("bridge") { try bridge() }
        if stages.contains("calibrate") { try calibrate() }
        if stages.contains("game") { try game(target: target) }
        if stages.contains("conversation") { try conversation(question: question, index: replyIndex) }
        if stages.contains("game"), stages.contains("conversation") { gameStayedQuiet(target: target) }
    }

    // MARK: Stages

    private func bridge() throws {
        tab("Bridge")
        for id in ["bridge.check.paired", "bridge.check.worn", "bridge.check.streaming"] {
            let row = app.descendants(matching: .any)[id]
            XCTAssertTrue(row.waitForExistence(timeout: 10), "\(id) missing")
        }
        // The streaming row turns done once the band has settled.
        let next = app.buttons["bridge.nextStep"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        // Calibration next, or straight to talking when a level is already saved from an earlier session.
        XCTAssertTrue(wait(timeout: 60) {
            next.label.localizedCaseInsensitiveContains("calibrat") || next.label.localizedCaseInsensitiveContains("talking")
        }, "next step never reached calibration or talking: \(next.label)")
        shot("bridge")
        record("bridge", "ready: \(next.label)")
    }

    private func calibrate() throws {
        tab("Calibrate")
        let start = app.buttons["cal.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let result = app.descendants(matching: .any)["cal.result"]
        // Settle (≤30 s) + normal breathing + 3 big breaths with rests: allow 4 minutes.
        XCTAssertTrue(result.waitForExistence(timeout: 240), "calibration never finished")
        let value = (result.value as? String) ?? ""
        shot("calibrate-\(value)")
        record("calibrate", value)
        if value == "failed" {
            // A failed run must offer its way forward; take the suggestion so the session can go on.
            let useAnyway = app.buttons["cal.useAnyway"]
            if useAnyway.exists { useAnyway.tap() } else { app.buttons["cal.retry"].firstMatch.tap() }
        } else {
            let done = app.buttons["cal.done"]
            if done.waitForExistence(timeout: 5) { done.tap() }
        }
        XCTAssertTrue(["saved", "failed"].contains(value), "unexpected calibration result \(value)")
    }

    private func game(target: String) throws {
        tab("Game")
        // The game starts on the simulated person's deep breath; Go is the tap fallback if it doesn't land in 60 s.
        let go = app.buttons["game.go"]
        let firstOption = app.descendants(matching: .any)["game.option.0"]
        if !firstOption.waitForExistence(timeout: 60), go.exists {
            record("game", "start breath not counted in 60 s; pressed Go")
            go.tap()
        }
        XCTAssertTrue(firstOption.waitForExistence(timeout: 30), "cross-off options never appeared")
        let said = app.staticTexts["game.youSaid"]
        let spoken = wait(timeout: 120) { said.exists && said.label.localizedCaseInsensitiveContains(target) }
        shot("game")
        record("game", "you said: \(said.exists ? said.label : "-")")
        XCTAssertTrue(spoken, "\"\(target)\" was not spoken; you said: \(said.exists ? said.label : "-")")
    }

    /// One band feeds both tabs, and only the one on screen may act on it: the breaths of the Conversation round must not
    /// have been read, picked or said by the Game behind it (its board offers the same reply texts).
    private func gameStayedQuiet(target: String) {
        tab("Game")
        let said = app.staticTexts["game.youSaid"]
        XCTAssertTrue(said.waitForExistence(timeout: 10))
        record("game", "after conversation, you said: \(said.label)")
        // A card that is the game's own word ("No.") was said on the Game tab, not leaked.
        let letters = { (text: String) in text.lowercased().filter(\.isLetter) }
        let leaked = replyTexts.filter {
            !$0.isEmpty && letters($0) != letters(target) && said.label.localizedCaseInsensitiveContains($0)
        }
        XCTAssertTrue(leaked.isEmpty, "the Game said \(leaked) while the Conversation tab was on screen")
    }

    private func conversation(question: String, index: Int) throws {
        tab("Conversation")
        let type = app.buttons["conv.type"]
        XCTAssertTrue(type.waitForExistence(timeout: 10))
        type.tap()
        let field = app.textFields["conv.typedField"].exists ? app.textFields["conv.typedField"]
            : app.textViews["conv.typedField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(question)
        app.buttons["conv.ask"].tap()

        let card = app.descendants(matching: .any)["conv.reply.\(index)"]
        XCTAssertTrue(card.waitForExistence(timeout: 30), "reply card \(index) never appeared")
        // Rule cards come first; AI cards replace them. Wait for the loading row to go (or 25 s), then read the target.
        let loading = app.descendants(matching: .any)["conv.loading"]
        _ = wait(timeout: 25) { !loading.exists }
        let wanted = card.label
        replyTexts = (0..<4).map { app.descendants(matching: .any)["conv.reply.\($0)"] }.filter(\.exists).map(\.label)
        record("conversation", "cards up; target[\(index)] = \(wanted)")
        let picked = app.descendants(matching: .any)["conv.picked"]
        XCTAssertTrue(picked.waitForExistence(timeout: 150), "no reply was picked")
        shot("conversation")
        record("conversation", "picked: \(picked.label)")
        XCTAssertTrue(picked.label.localizedCaseInsensitiveContains(wanted) || wanted.localizedCaseInsensitiveContains(picked.label),
                      "picked \"\(picked.label)\" but wanted \"\(wanted)\"")
    }

    // MARK: Helpers

    private func tab(_ name: String) {
        let button = app.tabBars.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(name) tab")
        button.tap()
    }

    private func wait(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return condition()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// One line the runner greps out of the log: `E2E| stage | detail`.
    private func record(_ stage: String, _ detail: String) {
        print("E2E| \(stage) | \(detail)")
    }
}
