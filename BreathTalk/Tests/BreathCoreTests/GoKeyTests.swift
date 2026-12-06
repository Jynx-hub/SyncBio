import Foundation
import Testing
@testable import BreathCore

/// Enter in the Mac terminal as the phone's Go button.
@Suite struct GoKeyTests {
    private func gameEngine() -> BreathTalkEngine {
        var config = BreathTalkEngine.Config.directInput
        config.mode = .game
        config.game = WaveGame.Config(breathsPerWord: 2)
        return BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
    }

    @Test func enterIsGoAndNeverABreath() {
        #expect(TerminalKey(byte: 13) == .go, "CR, what raw mode sends for Return")
        #expect(TerminalKey(byte: 10) == .go, "LF")
        #expect(TerminalKey(byte: UInt8(ascii: " ")) == .space)
        #expect(TerminalKey(byte: UInt8(ascii: "q")) == .quit)
        #expect(TerminalKey(byte: 4) == .quit, "Ctrl-D")
        #expect(TerminalKey(byte: UInt8(ascii: "c")) == .arm)
        #expect(TerminalKey(byte: UInt8(ascii: "m")) == .resume)
        #expect(TerminalKey(byte: UInt8(ascii: "x")) == .other)
    }

    @Test func goStartsTheGameWithoutADeepBreath() {
        let engine = gameEngine()
        _ = engine.handle(.tick(0))
        #expect(!engine.game.started)
        let press = GoKey.press(engine)
        #expect(press.started)
        #expect(press.outputs.contains(.game(.started)))
        #expect(engine.game.started)
    }

    @Test func goAgainDoesNothing() {
        let engine = gameEngine()
        _ = engine.handle(.tick(0))
        _ = GoKey.press(engine)
        let again = GoKey.press(engine)
        #expect(!again.started)
        #expect(again.outputs.isEmpty)
    }

    @Test func goIsIgnoredInMorseAndBeforeTheDeal() {
        let morse = BreathTalkEngine(config: .directInput, composer: Composer(store: InMemoryVocabularyStore()))
        _ = morse.handle(.tick(0))
        let inMorse = GoKey.press(morse)
        #expect(!inMorse.started)
        #expect(inMorse.outputs.isEmpty)

        let undealt = gameEngine()
        #expect(!undealt.game.isDealt, "nothing is dealt before the first event")
        let early = GoKey.press(undealt)
        #expect(!early.started)
        #expect(early.outputs.isEmpty)
        #expect(!undealt.game.started)
    }

    @Test func aBreathAfterGoPicksAWord() {
        let engine = gameEngine()
        _ = engine.handle(.tick(0))
        #expect(GoKey.press(engine).started)
        var spoken: [String] = []
        for (start, held) in [(1.0, 1.5), (5.0, 1.5)] {
            _ = engine.handle(.activity(true, at: start))
            spoken += engine.handle(.breath(.direct(start: start, end: start + held)))
                .compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
        }
        #expect(spoken.count == 1, "the first breath after Go counts; a deep breath isn't needed")
    }

    @Test func terminalHintsMentionEnter() {
        #expect(GoKey.startHint == "one deep breath or Enter starts the game")
        #expect(GoKey.notStarted.contains("Enter"))
        #expect(GoKey.stopped.contains("Enter"))
        #expect(GoKey.startedNote == "started (Go)")
    }

    @Test func mailboxTakesEachPressOnce() {
        let mailbox = GoMailbox()
        #expect(!mailbox.take())
        mailbox.press()
        mailbox.press()
        #expect(mailbox.take())
        #expect(!mailbox.take())
    }
}
