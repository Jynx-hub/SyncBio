import XCTest
@testable import BreathCore

final class HybridEngineTests: XCTestCase {
    func testWordWavesCannotEnterContextMode() {
        var config = BreathTalkEngine.Config.directInput
        config.mode = .game
        let e = BreathTalkEngine(config: config)
        XCTAssertFalse(e.canSwitchMode)
        XCTAssertFalse(e.setMorseRouting(false))
        XCTAssertTrue(e.morseEnabled)
        _ = e.handle(.tick(0))
        XCTAssertTrue(e.game.isDealt)
    }

    func testContextSymbolsDoNotBecomeMorseOrSpeech() {
        let e = BreathTalkEngine(config: .directInput)
        XCTAssertTrue(e.morseEnabled)
        XCTAssertTrue(e.setMorseRouting(false))
        let breath = BreathEvent.direct(start: 1, end: 2)
        let output = e.handle(.breath(breath))
        XCTAssertEqual(output, [.symbol(Symbol(kind: .dot, measure: 1), breath)])
        XCTAssertTrue(e.handle(.tick(20)).isEmpty)
        XCTAssertTrue(e.composer.currentWord.isEmpty)
        XCTAssertTrue(e.decoder.symbols.isEmpty)
    }
    func testPartialMorseCannotBeInterrupted() {
        let e = BreathTalkEngine(config: .directInput)
        _ = e.handle(.breath(.direct(start: 1, end: 2)))
        XCTAssertFalse(e.setMorseRouting(false))
        XCTAssertTrue(e.morseEnabled)
        XCTAssertEqual(e.decoder.symbols.count, 1)
    }
    func testResumeDropsOldBreathsAndRestoresPhraseShortcut() {
        let e = BreathTalkEngine(config: .directInput)
        XCTAssertTrue(e.setMorseRouting(false))
        _ = e.handle(.tick(20))
        XCTAssertTrue(e.setMorseRouting(true, notBefore: 20))
        _ = e.handle(.breath(.direct(start: 18, end: 21)))
        XCTAssertTrue(e.decoder.symbols.isEmpty)
        _ = e.handle(.breath(.direct(start: 22, end: 23)))
        _ = e.handle(.breath(.direct(start: 24, end: 29)))
        _ = e.handle(.breath(.direct(start: 30, end: 35)))
        let output = e.handle(.tick(45))
        XCTAssertTrue(output.contains(.effect(.speak("I need water"))))
    }
}
