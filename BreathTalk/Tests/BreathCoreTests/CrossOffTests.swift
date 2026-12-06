import Foundation
import Testing
@testable import BreathCore

private let B = BeatSymbol.breath, H = BeatSymbol.hold

/// Heart-rate timing for the game-level tests: 5 s beats, 3 s grace, a breath looked up 1.5 s before its start.
private let beatTiming = WaveGame.Timing.heartRate.beat(seconds: 5, grace: 3, lookback: 1.5)

private func crossGame(eight: Bool = false, inhaleExhale: Bool = false, options: [String] = []) -> WaveGame {
    var config = WaveGame.Config(breathsPerWord: eight ? 3 : 2)
    config.select = .crossoff
    config.inhaleExhale = inhaleExhale
    var game = WaveGame(config: config, timing: beatTiming)
    _ = game.deal(CrossOffOptions.make(suggested: options), now: 0)
    _ = game.start(now: 0)
    return game
}

/// Ticks the game every 0.1 s over `[from, to]`, with the breath forming then (if any) and the trace level.
private func run(_ game: inout WaveGame, from: Double, to: Double, forming: (Double) -> Double? = { _ in nil },
                 level: (Double) -> Double? = { _ in nil }) -> [GameEvent] {
    var out: [GameEvent] = []
    for t in stride(from: from, through: to + 1e-9, by: 0.1) {
        out += game.tick(now: t, pending: forming(t) != nil, formingSince: forming(t), level: level(t).map { (t, $0) })
    }
    return out
}

/// A detected breath that began at `start` and counted at `end`.
private func breathe(_ game: inout WaveGame, start: Double, end: Double) -> [GameEvent] {
    game.receive(Symbol(kind: .dot), at: end, startedAt: start)
}

private func picked(_ events: [GameEvent]) -> String? {
    events.lazy.compactMap { if case .picked(let choice, _) = $0 { choice.text } else { nil } }.first
}

private func steps(_ events: [GameEvent]) -> [SymbolKind] {
    events.compactMap { if case .step(let symbol, _) = $0 { symbol.kind } else { nil } }
}

@Suite struct CrossOffCodeTests {
    @Test func codesAreEqualLengthUniqueAndAllHoldGoesLast() {
        #expect(CrossOffCodes.assign(count: 2) == [[B], [H]])
        #expect(CrossOffCodes.assign(count: 4) == [[B, B], [B, H], [H, B], [H, H]])
        for count in [2, 3, 4, 5, 8] {
            let codes = CrossOffCodes.assign(count: count)
            let beats = CrossOffCodes.beats(for: count)
            #expect(codes.count == count)
            #expect(Set(codes.map { $0.map(\.rawValue).joined() }).count == count, "unique")
            #expect(codes.allSatisfy { $0.count == beats }, "same length: no code starts another")
            #expect(beats == Int(ceil(log2(Double(count)))))
        }
        #expect(CrossOffCodes.assign(count: 8).last == [H, H, H])
        #expect(CrossOffCodes.assign(count: 5).count == 5 && CrossOffCodes.beats(for: 5) == 3)
        #expect(CrossOffCodes.assign(count: 4, inhaleExhale: true)[1] == [.inhale, .exhale])
        #expect(CrossOffCodes.label([.dot, .dash], inhaleExhale: false) == "B·H")
    }

    @Test func gameLinesMatchTheCodes() {
        let game = crossGame()
        let codes = game.choices.map { $0.pattern.map { BeatSymbol.symbol(for: $0, inhaleExhale: false) } }
        #expect(codes == CrossOffCodes.assign(count: 4))
        #expect(game.choices.map(\.text) == ["Yes", "No", "Help", "Water"], "Help is never the all-hold code")
        #expect(crossGame(eight: true).choices.count == 8)
    }

    @Test func suggestedRepliesComeFirstThenTheFixedList() {
        #expect(CrossOffOptions.make(suggested: []).map(\.text) == CrossOffOptions.fallback)
        let merged = CrossOffOptions.make(suggested: ["Yes please", " no ", "", "Later"]).map(\.text)
        #expect(Array(merged.prefix(3)) == ["Yes please", "no", "Later"])
        #expect(!merged.contains("No"), "duplicates ignore case")
        #expect(merged.contains("Water") && merged.contains("I love you"))
        let game = crossGame(options: ["Coffee", "Tea"])
        #expect(game.choices.map(\.text) == ["Coffee", "Tea", "Yes", "No"])
    }
}

@Suite struct CrossOffGameTests {
    @Test func aBreathCrossesOffTheHoldOptions() {
        var game = crossGame()
        let counted = breathe(&game, start: 2, end: 4)
        #expect(counted.isEmpty, "counted, not judged yet")
        var out = run(&game, from: 0.1, to: 7.9)
        #expect(steps(out).isEmpty, "window 0 closes at 5 s, judged after its 3 s grace")
        out = run(&game, from: 8, to: 8)
        #expect(steps(out) == [.dot])
        #expect(game.remaining == [0, 1])
        #expect(game.verdicts.last?.crossedOff == ["Help", "Water"])
        #expect(game.verdicts.last?.symbol == .breath && game.verdicts.last?.breaths == 1)
    }

    @Test func theLastOptionLeftIsPicked() {
        var game = crossGame()
        _ = breathe(&game, start: 2, end: 4)
        let out = run(&game, from: 0.1, to: 13.1)
        #expect(steps(out) == [.dot, .dash])
        #expect(picked(out) == "No")
        #expect(game.started, "a pick with a breath in it keeps going")
    }

    @Test func severalBreathsInOneBeatAreOneB() {
        var game = crossGame()
        _ = breathe(&game, start: 1.6, end: 3)
        _ = breathe(&game, start: 4, end: 6)
        let out = run(&game, from: 0.1, to: 8.1)
        #expect(steps(out) == [.dot])
        #expect(game.verdicts.last?.breaths == 2)
    }

    @Test func sittingStillPicksTheAllHoldOptionOnceThenWaitsForAStart() {
        var game = crossGame()
        let out = run(&game, from: 0.1, to: 13.1)
        #expect(picked(out) == "Water")
        #expect(!game.started, "doing nothing speaks at most once per start")
    }

    @Test func undoBringsBackTheLastBeatsOptions() {
        var game = crossGame()
        let early = game.undoBeat(now: 1)
        #expect(!early, "nothing at the first beat")
        _ = breathe(&game, start: 2, end: 4)
        _ = run(&game, from: 0.1, to: 8.1)
        #expect(game.remaining == [0, 1])
        let undone = game.undoBeat(now: 8.2)
        #expect(undone)
        #expect(game.remaining == [0, 1, 2, 3])
        #expect(game.beats?.judged == [])
        #expect(game.beats?.clock.open == 0, "the beat is open again")
        // The beat runs afresh from the undo: a hold this time crosses off the B options.
        let out = run(&game, from: 8.3, to: 16.3)
        #expect(steps(out) == [.dash])
        #expect(game.remaining == [2, 3])
    }

    @Test func resetClearsTheRound() {
        var game = crossGame()
        _ = breathe(&game, start: 2, end: 4)
        _ = run(&game, from: 0.1, to: 8.1)
        let reset = game.resetCrossOff(now: 9)
        #expect(reset)
        #expect(game.breaths.isEmpty && game.remaining.count == 4)
        #expect(game.beats?.judged == [] && game.beats?.clock.windows.first?.from == 9)
    }

    @Test func aBreathIsCountedForTheBeatItStartedIn() {
        var game = crossGame()
        // Began 6.2 s (looked up at 4.7 s: window 0), shows from 6.2 s, counts at 9 s: after window 0's grace.
        var out = run(&game, from: 0.1, to: 8.9, forming: { $0 >= 6.2 ? 6.2 : nil })
        #expect(steps(out).isEmpty, "window 0 waits for the breath that began in it")
        out = breathe(&game, start: 6.2, end: 9)
        out += run(&game, from: 9, to: 9.1)
        #expect(steps(out) == [.dot])
        #expect(game.beats?.breaths[1] == nil, "not window 1")
    }

    @Test func aBreathFormingAtTheEdgeHoldsTheBeat() {
        var game = crossGame()
        _ = run(&game, from: 0.1, to: 4.7)
        _ = run(&game, from: 4.8, to: 10, forming: { _ in 4.8 })
        #expect(game.beats?.clock.open == 0, "held while it formed")
        _ = breathe(&game, start: 4.8, end: 10)
        let out = run(&game, from: 10.1, to: 13.4)
        #expect(steps(out) == [.dot], "held from 4.8 s with 0.2 s left: closes at 10.2 s, judged at 13.2 s")
    }

    @Test func aBreathAfterItsBeatsVerdictIsDroppedAsLate() {
        var game = crossGame()
        _ = run(&game, from: 0.1, to: 8.1)
        #expect(game.remaining == [2, 3], "window 0 was a hold")
        _ = breathe(&game, start: 4, end: 9)
        #expect(game.beats?.late == 1 && game.beats?.lastLateWindow == 0)
        #expect(game.remaining == [2, 3], "the verdict stands")
    }

    @Test func readingShowsTheOptionsABreathWouldKeep() {
        var game = crossGame()
        _ = run(&game, from: 0.1, to: 2)
        #expect(game.crossOffReading(formingSince: nil) == nil)
        #expect(game.crossOffReading(formingSince: 2) == [0, 1])
        _ = breathe(&game, start: 2, end: 4)
        _ = run(&game, from: 2.1, to: 8.1)
        #expect(game.crossOffReading(formingSince: 8) == [0], "beat 2: only Yes (B·B) keeps a B")
        var unstarted = WaveGame(config: crossGame().config, timing: beatTiming)
        _ = unstarted.deal(CrossOffOptions.make(suggested: []), now: 0)
        #expect(unstarted.crossOffReading(formingSince: 0.5) == nil)
    }

    @Test func readingNeverNamesABeatPastTheLastOne() {
        var game = crossGame()
        _ = breathe(&game, start: 0.3, end: 2.5)
        // Window 1 (5-10 s) is over but its verdict waits out the grace; window 2 opens at 10 s, past the 2-beat code.
        _ = run(&game, from: 0, to: 12.5)
        #expect(game.crossOff?.judging == 1, "beat 2 still waiting for its verdict")
        #expect(game.crossOffReadingWindow(formingSince: 12.0) == nil, "no third beat to read")
        #expect(game.crossOffReading(formingSince: 12.0) == nil)
        // A breath that began in the still-unjudged window 1 is the second beat: that one is read.
        #expect(game.crossOffReadingWindow(formingSince: 10.6) == 1)
    }

    @Test func experimentalReadsInhaleExhaleAndRepeatsANeutralBeat() {
        var game = crossGame(inhaleExhale: true)
        // Window 0: nothing clear, so it repeats.
        var out = run(&game, from: 0.1, to: 8.1)
        #expect(steps(out).isEmpty)
        #expect(game.verdicts.last?.symbol == .neutral && game.currentBeat == 0)
        // Window 1 (5–10 s): the trace dips under the threshold (looked up 1.5 s back): an exhale.
        out = run(&game, from: 8.2, to: 13.1, level: { $0 > 8 && $0 < 9 ? -1.4 : 0 })
        #expect(steps(out) == [.dash])
        #expect(game.verdicts.last?.symbol == .exhale)
        // Window 2 (10–15 s): a breath: an inhale.
        _ = breathe(&game, start: 12, end: 14)
        out = run(&game, from: 13.2, to: 18.1)
        #expect(game.verdicts.last?.symbol == .inhale)
        #expect(picked(out) == "Help", "E·I")
        #expect(game.started, "an exhale is an answer, not sitting still")
    }

    @Test func replyRoundsSendEachBeatAndTheNextBeatAnswersThePreview() {
        var game = crossGame()
        let cards = [ReplyState.Card(code: "..", text: "Sure"), ReplyState.Card(code: ".-", text: "Not now"),
                     ReplyState.Card(code: "-.", text: "Later")]
        let round = game.dealReplies(menuID: "m", cards: cards, transcript: "Walk?", now: 20)
        #expect(round != nil)
        _ = game.start(now: 20)
        _ = breathe(&game, start: 22, end: 24)
        var out = run(&game, from: 20.1, to: 33.1)
        #expect(steps(out) == [.dot, .dash])
        #expect(out.contains(.preview(WaveChoice(text: "Not now", isPhrase: true, pattern: [.dot, .dash]))))
        // Window 2 (30–35 s): a breath says it.
        _ = breathe(&game, start: 32, end: 34)
        out = run(&game, from: 33.2, to: 38.1)
        #expect(out == [.replyBreath(Symbol(kind: .dot))])
        out = run(&game, from: 38.2, to: 60)
        #expect(out.isEmpty, "the server takes it from here")
        let undone = game.undoBeat(now: 60)
        #expect(!undone, "no undo in reply rounds")
    }
}

@Suite struct CrossOffEngineTests {
    private func engine(inhaleExhale: Bool = false, suggested: [String] = []) -> BreathTalkEngine {
        var config = BreathTalkEngine.Config.directInput
        config.mode = .game
        config.game.select = .crossoff
        config.game.inhaleExhale = inhaleExhale
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        engine.suggestedOptions = suggested
        _ = engine.handle(.tick(0))
        _ = engine.start()
        return engine
    }

    private func said(_ out: [EngineOutput]) -> [String] {
        out.compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    /// Plays `code` on the hold button, as a person following the beat would: 0.3 s into each beat, a short press for
    /// B (or I), a long one (4 s, past the 3.5 s cutoff) for E, nothing for H. Returns the outputs and the time once the round picked (or its last
    /// beat was judged).
    private func play(_ engine: BreathTalkEngine, _ code: String, from: Double) -> ([EngineOutput], Double) {
        var out: [EngineOutput] = []
        var t = from
        func tick() { t += 0.05; out += engine.handle(.tick(t)) }
        func pickedYet() -> Bool { out.contains { if case .game(.picked) = $0 { true } else { false } } }
        for (beat, symbol) in code.enumerated() {
            let deadline = t + 20
            while t < deadline, !(engine.game.beats?.clock.open == beat
                                  && 3 - (engine.game.beats?.clock.remaining(at: t) ?? 0) >= 0.3) { tick() }
            guard symbol == "B" || symbol == "E" else { continue }
            let begin = t
            out += engine.handle(.activity(true, at: begin))
            while t < begin + (symbol == "E" ? 4.0 : 0.6) { tick() }
            out += engine.handle(.breath(.direct(start: begin, end: t)))
        }
        let deadline = t + 20
        while t < deadline, !pickedYet(), (engine.game.beats?.judging ?? 0) < code.count { tick() }
        tick()
        return (out, t)
    }

    @Test func eachCodeSpeaksItsOption() {
        let engine = engine()
        var t = 0.0
        var spoken: [String] = []
        for code in ["BH", "HB", "BB"] {
            let (out, end) = play(engine, code, from: t)
            spoken += said(out)
            t = end
        }
        #expect(spoken == ["No", "Help", "Yes"])
        let (out, end) = play(engine, "HH", from: t)
        #expect(said(out) == ["Water"])
        #expect(!engine.game.started, "all-hold: back to waiting for the start")
        _ = engine.start()
        let (again, _) = play(engine, "BB", from: end)
        #expect(said(again) == ["Yes"])
    }

    @Test func undoBeatAndResetButtons() {
        let engine = engine()
        let (_, t) = play(engine, "B", from: 0)
        #expect(engine.game.remaining == [0, 1])
        #expect(engine.undoBeat() == [.undo(.removedBeat("B"))])
        #expect(engine.game.remaining == [0, 1, 2, 3])
        #expect(engine.undoBeat() == [.undo(.nothing)])
        let (_, t2) = play(engine, "H", from: t)
        #expect(engine.game.remaining == [2, 3])
        #expect(engine.resetCrossOff() == [.game(.reset)])
        #expect(engine.game.remaining.count == 4)
        _ = t2
    }

    @Test func theLongHoldUndoTakesBackOneBeat() {
        let engine = engine()
        let (_, t) = play(engine, "B", from: 0)
        _ = engine.handle(.activity(true, at: t))
        let out = engine.handle(.breath(.direct(start: t, end: t + 9.5)))
        #expect(out.contains(.undo(.removedBeat("B"))))
        #expect(engine.game.remaining == [0, 1, 2, 3])
    }

    @Test func suggestedRepliesAreDealt() {
        let engine = engine(suggested: ["Coffee"])
        #expect(engine.game.choices.first?.text == "Coffee")
        let (out, _) = play(engine, "BB", from: 0)
        #expect(said(out) == ["Coffee"])
    }

    @Test func experimentalHoldButtonShortIsInhaleLongIsExhale() {
        let engine = engine(inhaleExhale: true)
        let (out, _) = play(engine, "EB", from: 0)
        #expect(said(out) == ["Help"])
        #expect(engine.game.verdicts.suffix(2).map(\.symbol) == [.exhale, .inhale])
    }

    @Test func readingGlowsWhileAPressFormsInTheOpenBeat() {
        let engine = engine()
        _ = engine.handle(.tick(0.5))
        #expect(engine.crossOffReading == nil)
        _ = engine.handle(.activity(true, at: 0.6))
        #expect(engine.crossOffReading == [0, 1])
        #expect(engine.crossOffReadingBeat == 0)
    }

    @Test func defaultSelectAndConfirmStayAsTheyWere() {
        #expect(WaveGame.Config().select == .code)
        var config = BreathTalkEngine.Config()
        config.mode = .game
        let code = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = code.handle(.tick(0))
        _ = code.start()
        #expect(!code.confirmsScanEarly)
        #expect(code.game.beats == nil)
    }
}

// MARK: The terminal screen's wording

@Suite struct CrossOffScreenTests {
    private func engine(inhaleExhale: Bool = false, suggested: [String] = []) -> BreathTalkEngine {
        var config = BreathTalkEngine.Config.directInput
        config.mode = .game
        config.game.select = .crossoff
        config.game.inhaleExhale = inhaleExhale
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        engine.suggestedOptions = suggested
        _ = engine.handle(.tick(0))
        return engine
    }

    @Test func beforeTheStartItSaysHowToStartAndShowsTheCodes() {
        let engine = engine()
        let status = CrossOffScreen.status(engine)
        #expect(status.contains("not started") && status.contains("Enter") && status.contains("deep breath"))
        let rows = CrossOffScreen.rows(engine)
        #expect(rows.count == 4)
        #expect(rows[0].contains("B·B") && rows[1].contains("B·H") && rows[2].contains("H·B") && rows[3].contains("H·H"))
        let all = CrossOffScreen.lines(engine, keys: true).joined(separator: "\n")
        #expect(!all.contains("short") && !all.contains("long") && !all.contains("hill"))
    }

    @Test func aStartedGameShowsTheBeatAndCountdown() {
        let engine = engine()
        _ = engine.start()
        _ = engine.handle(.tick(2))
        let status = CrossOffScreen.status(engine)
        #expect(status.contains("beat 1/2") && status.contains("B (breath) or H (hold)") && status.contains("s left"), "\(status)")
        #expect(CrossOffScreen.beatBar(engine)?.contains("█") == true)
        #expect(CrossOffScreen.inputLine(engine) == "input   _ · _")
    }

    @Test func crossedOffOptionsAreMarkedAndTheReadingShows() {
        let engine = engine()
        _ = engine.start()
        _ = engine.handle(.tick(0.5))
        _ = engine.handle(.activity(true, at: 0.6))
        let reading = CrossOffScreen.rows(engine)
        #expect(reading[0].contains("reading") && reading[1].contains("reading") && !reading[2].contains("reading"))
        #expect(CrossOffScreen.status(engine).contains("reading"))
        _ = engine.handle(.breath(.direct(start: 0.6, end: 1.0)))
        var t = 1.0
        while engine.game.remaining.count == 4, t < 20 { t += 0.1; _ = engine.handle(.tick(t)) }
        #expect(engine.game.remaining == [0, 1])
        let rows = CrossOffScreen.rows(engine)
        #expect(!rows[0].contains("crossed off") && !rows[1].contains("crossed off"))
        #expect(rows[2].contains("✗") && rows[2].contains("crossed off") && rows[3].contains("crossed off"))
        let struck = CrossOffScreen.rows(engine, style: .ansi)
        #expect(struck[2].contains("\u{1B}[9m"), "crossed-off lines are struck through")
        #expect(CrossOffScreen.inputLine(engine) == "input   B · _")
        #expect(CrossOffScreen.status(engine).contains("beat 2/2"))
    }

    @Test func helpAndWordingUseBeatsNotHills() {
        #expect(CrossOffScreen.help(keys: true, inhaleExhale: false).contains("hold space"))
        #expect(CrossOffScreen.help(keys: true, inhaleExhale: false).contains("do nothing = H"))
        #expect(CrossOffScreen.help(keys: false, inhaleExhale: true).contains("EXPERIMENTAL"))
        let game = engine().game
        let started = CrossOffScreen.startedLine(game)
        #expect(started.contains("2 beats") && started.contains("B (breath) or H (hold)"))
        #expect(CrossOffScreen.replyBreathLine(Symbol(kind: .dot), inhaleExhale: false) == "B beat → reply server")
        #expect(CrossOffScreen.replyBreathLine(Symbol(kind: .dash), inhaleExhale: false) == "H beat → reply server")
        #expect(CrossOffScreen.breathLine(Symbol(kind: .dash), inhaleExhale: false, direct: true, detail: "held 4.0 s").hasPrefix("breath → counted"))
        #expect(CrossOffScreen.breathLine(Symbol(kind: .dash), inhaleExhale: true, direct: true, detail: "held 4.0 s").hasPrefix("breath → E"))
    }

    @Test func experimentalCodesAreInhaleExhale() {
        let engine = engine(inhaleExhale: true)
        let rows = CrossOffScreen.rows(engine)
        #expect(rows[0].contains("I·I") && rows[3].contains("E·E"))
        #expect(CrossOffScreen.status(engine).contains("not started"))
    }

    @Test func verdictLinesMatchThePlainLog() {
        let v = CrossOffVerdict(serial: 1, beat: 0, symbol: .breath, breaths: 1, crossedOff: ["Help", "Water"], left: 2)
        #expect(CrossOffScreen.verdictLine(v) == "beat 1: B (1 breath) → 2 left · crossed off: Help, Water")
    }
}
