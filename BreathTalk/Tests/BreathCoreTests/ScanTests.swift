import Foundation
import Testing
@testable import BreathCore

@Suite struct ScanCursorTests {
    @Test func stepsEveryDwellAndWrapsAround() {
        var cursor = ScanCursor(count: 4, dwell: 5, now: 0)
        var lit: [Int] = []
        for t in [0, 4.99, 5, 19.99, 20] {
            cursor.advance(to: t, hold: false)
            lit.append(cursor.lit)
        }
        #expect(lit == [0, 0, 1, 3, 0])
        #expect(cursor.steps == 4)
    }

    @Test func holdingFreezesTheHighlight() {
        var cursor = ScanCursor(count: 4, dwell: 5, now: 0)
        cursor.advance(to: 3, hold: false)
        cursor.advance(to: 3.5, hold: true)
        cursor.advance(to: 9, hold: true)
        #expect(cursor.lit == 0, "held from 3.5 s")
        #expect(abs(cursor.stepRemaining(at: 9) - 1.5) < 1e-9, "the rest of its dwell waits for the hold to end")
        cursor.advance(to: 10, hold: false)
        #expect(cursor.lit == 0, "3.5 s lit before the hold, 1 s after")
        cursor.advance(to: 11, hold: false)
        #expect(cursor.lit == 1)
        #expect(cursor.option(at: 4) == 0, "lit through the hold")
        #expect(cursor.option(at: 11) == 1)
    }

    @Test func aLookupOnAStepPicksTheNewlyLitOption() {
        var cursor = ScanCursor(count: 4, dwell: 5, now: 0)
        cursor.advance(to: 12, hold: false)
        #expect(cursor.option(at: 5.0) == 1)
        #expect(cursor.option(at: 4.999) == 0)
        #expect(cursor.option(at: 10) == 2)
    }

    @Test func aLookupFromBeforeTheOptionsShowedPicksNothing() {
        let cursor = ScanCursor(count: 4, dwell: 5, now: 10)
        #expect(cursor.option(at: 9.9) == nil)
        #expect(cursor.option(at: 10) == 0)
    }

    @Test func lookupsPastTheLastUpdateAreWorkedOut() {
        var cursor = ScanCursor(count: 3, dwell: 2, now: 0)
        cursor.advance(to: 1, hold: false)
        #expect(cursor.option(at: 2.5) == 1, "not stale at 0")
        #expect(cursor.option(at: 6.5) == 0, "wrapped")
        cursor.advance(to: 7, hold: false)
        #expect(cursor.option(at: 6.5) == 0, "the same once the clock gets there")
    }

    @Test func pagingWaitsForWholeCycles() {
        var cursor = ScanCursor(count: 4, dwell: 5, now: 0)
        #expect(cursor.remaining(untilSteps: 8, at: 0) == 40)
        cursor.advance(to: 12, hold: false)
        #expect(cursor.remaining(untilSteps: 8, at: 12) == 28)
        cursor.advance(to: 40, hold: false)
        #expect(cursor.remaining(untilSteps: 8, at: 40) == 0)
    }
}

private let short = Symbol(kind: .dot)
private let long = Symbol(kind: .dash)
private let six = ["yes", "no", "water", "pain", "help", "nurse"].map { VocabEntry(text: $0) }

private func scanGame(timing: WaveGame.Timing = .heartRate, challenge: Bool = false) -> WaveGame {
    var config = WaveGame.Config(challenge: challenge)
    config.select = .scan
    var game = WaveGame(config: config, timing: timing)
    _ = game.deal(six, now: 0)
    _ = game.start(now: 0)
    return game
}

private func picked(_ events: [GameEvent]) -> String? {
    events.lazy.compactMap { if case .picked(let choice, _) = $0 { choice.text } else { nil } }.first
}

/// Word Waves with scanning: the choices light up in turn and one breath picks the lit one.
@Suite struct WaveGameScanTests {
    @Test func oneBreathPicksTheLitWord() {
        var game = scanGame()
        _ = game.tick(now: 6, pending: false)
        #expect(game.scanLit == 1)
        let out = game.receive(short, at: 9, startedAt: 7)
        #expect(out == [.step(short, remaining: [0, 1]), .step(long, remaining: [1]),
                        .picked(WaveChoice(text: "no", isPhrase: false, pattern: [.dot, .dash]), hit: nil)],
                "the lit word's line, fed through the usual steps")
        #expect(game.score.picks == 1)
    }

    @Test func aLongOrUnsureBreathPicksTheSameWord() {
        for symbol in [long, Symbol(kind: .dash, uncertain: true), Symbol(kind: .dot, uncertain: true)] {
            var game = scanGame()
            #expect(picked(game.receive(symbol, at: 12, startedAt: 8)) == "no")
        }
    }

    @Test func aPickAfterAFullCycleWrapsAround() {
        var game = scanGame()
        _ = game.tick(now: 21, pending: false)
        #expect(game.scanLit == 0)
        #expect(picked(game.receive(short, at: 25, startedAt: 23.5)) == "yes")
    }

    @Test func silenceNeverPicks() {
        var game = scanGame()
        var events: [GameEvent] = []
        var lit: Set<Int> = []
        for step in 1...400 {
            events += game.tick(now: Double(step) * 0.25, pending: false)
            if let index = game.scanLit { lit.insert(index) }
            if step == 159 { #expect(game.page == 0, "two cycles of 4 × 5 s before the next page") }
            if step == 160 { #expect(game.page == 1) }
        }
        #expect(lit == [0, 1, 2, 3])
        #expect(picked(events) == nil)
        #expect(events.last == .stopped, "two quiet pages, then it waits for a start")
        #expect(!game.started)
    }

    @Test func aBreathJustAfterAStepPicksTheOptionLitBeforeIt() {
        var game = scanGame()
        _ = game.tick(now: 6, pending: false)
        #expect(game.scanLit == 1, "the highlight has moved on")
        #expect(picked(game.receive(short, at: 9, startedAt: 5.8)) == "yes", "heart rate rose after the inhale began")
    }

    @Test func theHighlightHoldsWhileABreathIsForming() {
        var game = scanGame()
        _ = game.tick(now: 3, pending: false)
        _ = game.tick(now: 4, pending: true)
        _ = game.tick(now: 9, pending: true)
        #expect(game.scanLit == 0)
        _ = game.tick(now: 9.5, pending: false)
        #expect(game.scanLit == 0, "the rest of its dwell after the hold")
        _ = game.tick(now: 10.1, pending: false)
        #expect(game.scanLit == 1)
    }

    @Test func nothingPicksBeforeTheStartOrFromBeforeIt() {
        var config = WaveGame.Config()
        config.select = .scan
        var game = WaveGame(config: config)
        _ = game.deal(six, now: 0)
        #expect(game.receive(short, at: 3) == [.notStarted(short)])
        _ = game.tick(now: 9, pending: false)
        #expect(game.scanLit == nil, "no highlight while it waits")
        #expect(game.receive(long, at: 10, deep: true, startedAt: 4) == [.started], "the deep breath picks nothing")
        #expect(game.receive(short, at: 12, startedAt: 10.5).isEmpty, "started before the scan did: its tail")
        #expect(picked(game.receive(short, at: 14, startedAt: 12)) == "yes", "the scan starts over at the start")
    }

    @Test func challengeModeScoresScanPicks() {
        var game = scanGame(challenge: true)
        let target = game.target!
        let start = Double(target) * 5 + 2
        guard case .picked(_, let hit)? = game.receive(short, at: start + 3, startedAt: start).last else {
            Issue.record("no pick"); return
        }
        #expect(hit == true)
        #expect(game.score.hits == 1)
    }

    @Test func codeModeHasNoHighlight() {
        var game = WaveGame()
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        _ = game.tick(now: 6, pending: false)
        #expect(game.cursor == nil && game.scanLit == nil)
        #expect(game.receive(short, at: 9, startedAt: 7) == [.step(short, remaining: [0, 1])], "breaths still spell lines")
    }
}

/// Reply cards with scanning: the lit card's code goes to the reply server, then Say it / Back are scanned.
@Suite struct WaveGameScanReplyTests {
    let cards = [ReplyState.Card(code: "..", text: "Water, please."), ReplyState.Card(code: ".-", text: "Juice, please."),
                 ReplyState.Card(code: "-.", text: "Neither."), ReplyState.Card(code: "--", text: "Later.")]

    @Test func aPickSendsTheCardsCodeThenSayItOrBackIsScanned() {
        var config = WaveGame.Config()
        config.select = .scan
        var game = WaveGame(config: config)
        _ = game.dealReplies(menuID: "m1", cards: cards, transcript: nil, now: 0)
        #expect(game.receive(long, at: 2, deep: true) == [.started])
        _ = game.tick(now: 8, pending: false)
        #expect(game.scanLit == 1)
        let juice = WaveChoice(text: "Juice, please.", isPhrase: true, pattern: [.dot, .dash])
        #expect(game.receive(short, at: 11, startedAt: 9) == [.step(short, remaining: [0, 1]), .step(long, remaining: [1]),
                                                               .preview(juice)])
        #expect(game.isConfirmScan && game.scanLit == 0, "Say it lights first")
        #expect(game.receive(short, at: 13, startedAt: 12).isEmpty, "the picking breath's tail says nothing")
        #expect(game.receive(long, at: 15, startedAt: 13) == [.replyBreath(short)], "Say it: a short breath to the server")
        _ = game.tick(now: 17, pending: false)
        #expect(game.scanLit == 1)
        #expect(game.receive(short, at: 19, startedAt: 18) == [.replyBreath(long)], "Back: a long breath to the server")
        #expect(game.resolveReply(.restart, now: 20) == [.reset])
        #expect(!game.isConfirmScan && game.cursor?.count == 4, "back to scanning the cards")
        #expect(game.resolveReply(.confirmed("Juice, please."), now: 21).isEmpty, "only a previewed reply is said")
    }
}

/// The engine with scanning, on timed input.
@Suite struct EngineScanTests {
    private func engine() -> BreathTalkEngine {
        var config = BreathTalkEngine.Config.directInput
        config.mode = .game
        config.game.select = .scan
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        _ = engine.start()
        return engine
    }

    private func said(_ out: [EngineOutput]) -> [String] {
        out.compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    @Test func aHeldKeyFreezesTheHighlightAndPicksByKeyDown() {
        let engine = engine()
        let third = engine.game.choices[2].text
        var out: [EngineOutput] = []
        for t in stride(from: 0.1, through: 5.5, by: 0.1) { out += engine.handle(.tick(t)) }
        #expect(engine.game.scanLit == 2, "2.5 s each: the third is lit from 5 s")
        out += engine.handle(.activity(true, at: 5.6))
        for t in stride(from: 5.7, through: 9.0, by: 0.1) { out += engine.handle(.tick(t)) }
        #expect(engine.game.scanLit == 2, "held while the key is down")
        out += engine.handle(.breath(.direct(start: 5.6, end: 9.1)))
        #expect(said(out) == [third])
        // The next round: a tap just after a step picks the option lit just before it.
        let first = engine.game.choices[0].text
        for t in stride(from: 9.2, through: 11.75, by: 0.05) { _ = engine.handle(.tick(t)) }
        #expect(engine.game.scanLit == 1, "dealt at 9.1 s: the second is lit from 11.6 s")
        _ = engine.handle(.activity(true, at: 11.8))
        #expect(said(engine.handle(.breath(.direct(start: 11.8, end: 12.3)))) == [first])
    }
}

/// `{PICK n}` and `{BREATHE}` in sim scripts.
@Suite struct ScanScriptTests {
    private func gameConfig(select: SelectMode) -> BreathTalkEngine.Config {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = select
        return config
    }

    private func spoken(_ script: String, select: SelectMode, seed: UInt64) throws -> [String] {
        let config = gameConfig(select: select)
        let source = try ScriptedSource(script: script, seed: seed, engine: config)
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        // Scanning starts with the simulated user's deep breath; code mode with Go, as the simulation's own engine.
        if select == .code { _ = engine.start() }
        return source.allEvents().flatMap(engine.handle).compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    @Test func pickAndBreatheParse() throws {
        #expect(try BreathScript.parse("{PICK 3}{breathe}") == [.pick(3), .breathe])
        #expect(throws: BreathScript.ParseError.unknownCommand("PICK 0")) { try BreathScript.parse("{PICK 0}") }
        #expect(throws: BreathScript.ParseError.unknownCommand("PICK")) { try BreathScript.parse("{PICK}") }
        #expect(throws: BreathScript.ParseError.unknownCommand("BREATHE 2")) { try BreathScript.parse("{BREATHE 2}") }
        #expect(BreathScript.expectedText(try BreathScript.parse("{PICK 2}")) == "")
    }

    @Test func generatedHeartbeatsPickTheThirdThenTheFirstByScanning() throws {
        // The same words as breathing their lines: long·short is the third, short·short the first.
        let expected = try spoken("{PICK 3}{PICK 1}", select: .code, seed: 1)
        #expect(expected.count == 2)
        var right = 0
        for seed: UInt64 in 1...5 where try spoken("{PICK 3}{PICK 1}", select: .scan, seed: seed) == expected { right += 1 }
        #expect(right >= 4, "\(right) of 5 seeds")
    }
}
