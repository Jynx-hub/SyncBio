import Foundation
import Testing
@testable import BreathCore

/// Taking back a letter, word or pick: a 9 s hold on timed input, the UNDO command (`----`) in Morse on the band.
@Suite struct UndoTests {
    private func engine(_ config: BreathTalkEngine.Config) -> BreathTalkEngine {
        BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
    }

    /// Breathes timed breaths ("." 1.5 s, "-" 5.5 s, "U" a 10 s undo hold), then ticks `rest` seconds after each code.
    @discardableResult
    private func breathe(_ codes: [String], into engine: BreathTalkEngine, rest: Double = 8) -> [EngineOutput] {
        var out: [EngineOutput] = []
        var t = engine.now + 1
        for code in codes {
            for c in code {
                let held = c == "." ? 1.5 : c == "-" ? 5.5 : 10
                out += engine.handle(.activity(true, at: t))
                out += engine.handle(.breath(.direct(start: t, end: t + held)))
                t += held + 1
            }
            for _ in 0..<Int(rest * 10) {
                t += 0.1
                out += engine.handle(.tick(t))
            }
        }
        return out
    }

    private func undos(_ out: [EngineOutput]) -> [UndoResult] {
        out.compactMap { if case .undo(let result) = $0 { result } else { nil } }
    }

    @Test func gestureMatchesOnlyLongHoldsAndNotTheBandByDefault() {
        let gesture = UndoGesture.default
        let dash = Symbol(kind: .dash, measure: 9.5)
        #expect(gesture.matches(dash, .direct(start: 0, end: 9.5), sigma: nil, uncappedThreshold: nil))
        #expect(!gesture.matches(Symbol(kind: .dash, measure: 6), .direct(start: 0, end: 6), sigma: nil, uncappedThreshold: nil))
        let band = BreathEvent(start: 0, end: 12, width: 9, rise: 6, climb: 9, peak: 40, origin: .detected)
        #expect(!gesture.matches(dash, band, sigma: 1, uncappedThreshold: 4))
        var height = UndoGesture()
        height.depthFactor = 5
        #expect(height.matches(dash, band, sigma: 1, uncappedThreshold: 4))
    }

    @Test func morseUndoOrder() {
        let engine = engine(.directInput)
        // "I", word gap: said "i". Then "T" spelled; then "." part-way.
        breathe([".."], into: engine, rest: 13)
        #expect(engine.composer.sentence.count == 1)
        breathe(["-"], into: engine)
        #expect(engine.composer.currentWord == "T")
        // The letter being breathed goes first.
        _ = engine.handle(.breath(.direct(start: engine.now + 1, end: engine.now + 2.5)))
        var out = engine.handle(.breath(.direct(start: engine.now + 1, end: engine.now + 11)))
        #expect(undos(out) == [.clearedSymbols(".")])
        #expect(engine.decoder.symbols.isEmpty)
        // Then the word's last letter, then the last word said.
        out = engine.handle(.breath(.direct(start: engine.now + 1, end: engine.now + 11)))
        #expect(undos(out) == [.removedLetter("T")])
        #expect(engine.composer.currentWord.isEmpty)
        let said = engine.composer.sentence.last
        out = engine.handle(.breath(.direct(start: engine.now + 1, end: engine.now + 11)))
        #expect(undos(out) == [.removedWord(said ?? "")])
        #expect(engine.composer.sentence.isEmpty)
        // Nothing left: it says so, and the hold never decodes as a dash.
        out = engine.handle(.breath(.direct(start: engine.now + 1, end: engine.now + 11)))
        #expect(undos(out) == [.nothing])
        #expect(!out.contains { if case .symbol = $0 { true } else { false } })
        #expect(engine.decoder.symbols.isEmpty)
    }

    @Test func aHoldFromBeforeMorseResumedIsNotAnUndo() {
        let engine = engine(.directInput)
        #expect(engine.setMorseRouting(false))
        _ = engine.handle(.tick(engine.now + 5))
        #expect(engine.setMorseRouting(true, notBefore: engine.now))
        // Begun before the resume: dropped like any breath from then, never an undo.
        var out = engine.handle(.breath(.direct(start: engine.now - 2, end: engine.now + 8)))
        #expect(undos(out).isEmpty)
        // One that starts after it is an undo (with nothing to take back yet).
        out = engine.handle(.breath(.direct(start: engine.now + 1, end: engine.now + 11)))
        #expect(undos(out) == [.nothing])
    }

    @Test func theUndoCommandTakesBackALetterOrAWord() throws {
        let composer = Composer(store: InMemoryVocabularyStore())
        _ = composer.handle(.letter("H", alternates: []))
        _ = composer.handle(.letter("E", alternates: []))
        _ = composer.handle(.command(.undo))
        #expect(composer.currentWord == "H")
        #expect(composer.lastLetter == "H")
        _ = composer.handle(.letter("I", alternates: []))
        _ = composer.handle(.wordGap)
        #expect(composer.sentence == ["hi"])
        _ = composer.handle(.command(.undo))
        #expect(composer.sentence.isEmpty)
        #expect(MorseDecoder.lookup("----") == .command(.undo))
        #expect(try BreathScript.parse("{UNDO}") == [.code("----", label: "{UNDO}")])
    }

    @Test func engineReportsTheUndoCommand() {
        let engine = engine(.directInput)
        breathe(["...."], into: engine)
        #expect(engine.composer.currentWord == "H")
        let out = breathe(["----"], into: engine)
        #expect(undos(out) == [.removedLetter("H")])
        #expect(engine.composer.currentWord.isEmpty)
    }

    @Test func simulatedUndoAfterAWordTakesItBack() throws {
        let engine = engine(.init())
        var spoken: [String] = []
        var results: [UndoResult] = []
        for event in try ScriptedSource(script: "HI {UNDO}", physiology: .init(), seed: 1).allEvents() {
            for output in engine.handle(event) {
                if case .undo(let result) = output { results.append(result) }
                if case .effect(.speak(let text)) = output { spoken.append(text) }
            }
        }
        #expect(results == [.removedWord("hi")])
        #expect(spoken == ["hi"])
        #expect(engine.composer.sentence.isEmpty)
    }

    @Test func gameUndoCancelsAPartWayWordThenTheLastPick() {
        var config = BreathTalkEngine.Config.directInput
        config.mode = .game
        let engine = engine(config)
        _ = engine.handle(.tick(0))
        // Not started: a long hold is the deep start, not an undo.
        var out = breathe(["U"], into: engine, rest: 1)
        #expect(undos(out).isEmpty)
        #expect(engine.game.started)
        // One breath of a two-breath word, then undo: the ball goes back.
        breathe(["."], into: engine, rest: 1)
        #expect(engine.game.breaths.count == 1)
        out = breathe(["U"], into: engine, rest: 1)
        #expect(undos(out) == [.cancelledWord])
        #expect(engine.game.breaths.isEmpty)
        // A whole word picked, then undo: it leaves the sentence and new words are dealt.
        breathe([".", "."], into: engine, rest: 1)
        #expect(engine.composer.sentence.count == 1)
        out = breathe(["U"], into: engine, rest: 1)
        #expect(undos(out).first.map { if case .removedWord = $0 { true } else { false } } == true)
        #expect(engine.composer.sentence.isEmpty)
        #expect(out.contains { if case .game(.round) = $0 { true } else { false } })
    }

    @Test func offWhenTurnedOffAndInAccuracy() {
        var config = BreathTalkEngine.Config.directInput
        config.undo = nil
        let engine = engine(config)
        let out = breathe(["U"], into: engine)
        #expect(undos(out).isEmpty)
        #expect(out.contains { if case .symbol(let s, _) = $0 { s.kind == .dash } else { false } })
        #expect(AccuracyBaseline.makeEngine(.directInput).config.undo == nil)
    }
}
