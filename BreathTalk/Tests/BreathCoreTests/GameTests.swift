import Foundation
import Testing
@testable import BreathCore

private let short = Symbol(kind: .dot)
private let long = Symbol(kind: .dash)

private func entries(_ texts: [String]) -> [VocabEntry] { texts.map { VocabEntry(text: $0) } }

@Suite struct WaveGameTests {
    let six = entries(["yes", "no", "water", "pain", "help", "nurse"])

    @Test func patternsAreUniqueAndQuickestFirst() {
        #expect(WaveGame.patterns(breaths: 2) == [[.dot, .dot], [.dot, .dash], [.dash, .dot], [.dash, .dash]])
        let three = WaveGame.patterns(breaths: 3)
        #expect(three.count == 8)
        #expect(Set(three.map { String($0.map(\.rawValue)) }).count == 8)
        #expect(three.first == [.dot, .dot, .dot])
        #expect(three.last == [.dash, .dash, .dash])
    }

    @Test func dealGivesTheLikeliestWordTheQuickestLine() {
        var game = WaveGame()
        guard case .round(let choices, 0, nil) = game.deal(six, now: 0) else { Issue.record("no round"); return }
        #expect(choices.map(\.text) == ["yes", "no", "water", "pain"])
        #expect(choices.map(\.code) == ["..", ".-", "-.", "--"])
    }

    @Test func nothingCountsUntilADeepBreathOrGo() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        #expect(!game.started)
        #expect(game.receive(short, at: 3) == [.notStarted(short)], "ordinary breathing picks nothing")
        #expect(game.tick(now: 60, pending: false).isEmpty, "no paging while it waits")
        #expect(game.refreshRemaining(now: 60) == nil && game.page == 0)
        #expect(game.receive(long, at: 62, deep: true) == [.started], "the deep breath starts it and picks nothing")
        #expect(game.breaths.isEmpty)
        #expect(game.refreshRemaining(now: 62) == game.timing.refreshAfter, "the page timer counts from the start")
        #expect(game.receive(short, at: 66) == [.step(short, remaining: [0, 1])])
        var go = WaveGame()
        _ = go.deal(six, now: 0)
        #expect(go.start(now: 5) == [.started])
        #expect(go.start(now: 6).isEmpty, "already started")
        #expect(go.receive(short, at: 8) == [.step(short, remaining: [0, 1])])
    }

    @Test func anIdleSpellWaitsForTheNextStart() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        _ = game.receive(short, at: 5)
        _ = game.receive(short, at: 10)
        _ = game.deal(six, now: 10)
        #expect(game.tick(now: 55, pending: false) == [.idle])
        #expect(!game.started)
        _ = game.deal(six, now: 55)
        #expect(game.receive(short, at: 60) == [.notStarted(short)])
    }

    @Test func aStartWithNoBreathsStopsInsteadOfPaging() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        _ = game.tick(now: 15, pending: false)
        #expect(game.page == 1)
        #expect(game.tick(now: 45, pending: false) == [.stopped], "no word and no breath: back to waiting")
        #expect(!game.started && game.page == 1, "the words on screen stay")
        #expect(game.tick(now: 200, pending: false).isEmpty && game.page == 1, "no more paging while it waits")
        #expect(game.receive(short, at: 201) == [.notStarted(short)])
    }

    @Test func twoBreathsPickAWord() {
        var game = WaveGame()
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        #expect(game.receive(long, at: 5) == [.step(long, remaining: [2, 3])])
        let out = game.receive(short, at: 12)
        #expect(out == [.step(short, remaining: [2]), .picked(WaveChoice(text: "water", isPhrase: false, pattern: [.dash, .dot]), hit: nil)])
        #expect(game.choices.isEmpty)
        #expect(game.breaths.isEmpty)
    }

    @Test func anUnsureBreathCountsAsItsLikelierReading() {
        var game = WaveGame()
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        let unsure = Symbol(kind: .dot, uncertain: true, measure: 2.3)
        #expect(game.receive(unsure, at: 5) == [.step(unsure, remaining: [0, 1])])
        #expect(game.breaths == [.dot])
    }

    @Test func halfAWordThenNothingSendsTheBallBack() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        _ = game.receive(short, at: 10)
        #expect(game.tick(now: 25.9, pending: false).isEmpty)
        #expect(game.tick(now: 30, pending: true).isEmpty, "a breath may be forming")
        #expect(game.tick(now: 30, pending: false) == [.reset])
        #expect(game.breaths.isEmpty)
        #expect(game.choices.map(\.text) == ["yes", "no", "water", "pain"], "same words, ball back at the start")
    }

    @Test func aQuietRoundShowsTheNextPageAndWrapsAround() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        #expect(game.tick(now: 14.9, pending: false).isEmpty)
        guard case .round(let next, 1, _) = game.tick(now: 15, pending: false).first else { Issue.record("no page 2"); return }
        #expect(next.map(\.text) == ["help", "nurse"])
        guard case .round(let first, 0, _) = game.tick(now: 30, pending: false).first else { Issue.record("no wrap"); return }
        #expect(first.map(\.text) == ["yes", "no", "water", "pain"])
    }

    @Test func settlingHoldsTheTimers() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        game.hold(now: 30)
        #expect(game.tick(now: 44, pending: false).isEmpty)
        #expect(game.refreshRemaining(now: 44) == 1)
    }

    @Test func aLongQuietAfterAWordEndsTheSentence() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        _ = game.receive(short, at: 5)
        _ = game.receive(short, at: 10)
        _ = game.deal(six, now: 10)
        #expect(game.tick(now: 54, pending: false).allSatisfy { if case .round = $0 { true } else { false } })
        #expect(game.tick(now: 55, pending: false) == [.idle])
        #expect(game.tick(now: 200, pending: false).allSatisfy { $0 != .idle }, "idle is said once")
    }

    @Test func theSentenceEndsInsteadOfFlashingAPageDueAtTheSameMoment() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        _ = game.receive(short, at: 5)
        _ = game.receive(short, at: 10)
        _ = game.deal(six, now: 10)
        _ = game.tick(now: 25, pending: false)
        _ = game.tick(now: 40, pending: false)
        #expect(game.tick(now: 55, pending: false) == [.idle], "page 4 is due at 55 s too")
    }

    @Test func relaxingAfterABreathHoldsTheStepAndPageTimers() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        _ = game.receive(short, at: 10)
        game.relax(now: 13)
        #expect(game.stepRemaining(now: 13) == 16, "counts from ready, not from the peak")
        _ = game.receive(short, at: 20)
        _ = game.deal(six, now: 20)
        game.relax(now: 23)
        #expect(game.refreshRemaining(now: 23) == 15)
        #expect(game.score.secondsPerWord == 20, "word times still count the tail")
    }

    @Test func aLineWithNoWordStartsTheWordAgain() {
        var game = WaveGame()
        _ = game.deal(entries(["yes", "no", "water"]), now: 0)
        _ = game.start(now: 0)
        #expect(game.receive(long, at: 5) == [.step(long, remaining: [2])])
        #expect(game.receive(long, at: 12) == [.step(long, remaining: []), .reset])
        #expect(game.choices.count == 3)
    }

    @Test func eightChoicesTakeThreeBreaths() {
        var game = WaveGame(config: WaveGame.Config(breathsPerWord: 3))
        _ = game.deal(entries((1...10).map { "w\($0)" }), now: 0)
        _ = game.start(now: 0)
        #expect(game.choices.count == 8)
        _ = game.receive(long, at: 5)
        _ = game.receive(short, at: 12)
        let out = game.receive(long, at: 20)
        #expect(out.last == .picked(WaveChoice(text: "w6", isPhrase: false, pattern: [.dash, .dot, .dash]), hit: nil))
    }

    @Test func wordTimesIncludeEarlierPages() {
        var game = WaveGame(timing: .heartRate)
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        _ = game.tick(now: 15, pending: false)
        #expect(game.page == 1)
        _ = game.receive(short, at: 20)
        _ = game.receive(short, at: 23)
        #expect(game.score.secondsPerWord == 23)
    }

    @Test func challengeScoresHitsAndMisses() {
        var game = WaveGame(config: WaveGame.Config(challenge: true, seed: 7))
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        let target = try! #require(game.target)
        for kind in game.choices[target].pattern { _ = game.receive(Symbol(kind: kind), at: 10) }
        #expect(game.score.hits == 1)
        #expect(game.score.streak == 1)

        _ = game.deal(six, now: 20)
        let other = game.choices[game.choices.indices.first { $0 != game.target }!]
        var last: [GameEvent] = []
        for kind in other.pattern { last = game.receive(Symbol(kind: kind), at: 30) }
        #expect(last.last == .picked(other, hit: false))
        #expect(game.score.misses == 1)
        #expect(game.score.streak == 0)
        #expect(game.score.bestStreak == 1)
        #expect(game.score.accuracy == 0.5)
        #expect(game.score.secondsPerWord == 10)
    }
}

@Suite struct WaveChoiceTests {
    @Test func aNewSentenceStartsWithTheMostUrgentPhrases() {
        let composer = Composer(store: InMemoryVocabularyStore())
        #expect(composer.wordChoices().prefix(4).map(\.text) == ["Yes", "No", "I need water", "I'm in pain"])
    }

    @Test func midSentenceWordsComeBeforePhrases() {
        let choices = Vocabulary().choices(after: "need", excluding: ["need"])
        #expect(choices.prefix(4).map(\.text) == ["water", "pain", "help", "nurse"])
        #expect(!choices.prefix(8).contains { $0.isPhrase || $0.shortcut != nil })
    }

    @Test func wordsSaidAfterThisOneComeFirst() {
        var vocabulary = Vocabulary()
        vocabulary.learnWord("i", previous: nil)
        vocabulary.learnWord("cold", previous: "i")
        #expect(vocabulary.choices(after: "i").first?.text == "cold")
    }

    @Test func aPhrasesLastWordIsntOfferedRightAfterIt() {
        let composer = Composer(store: InMemoryVocabularyStore())
        _ = composer.say(choice: WaveChoice(text: "I need water", isPhrase: true, pattern: [.dot, .dot]))
        let next = composer.wordChoices().map { $0.text.lowercased() }
        #expect(!next.contains("water"))
        #expect(!next.contains("i need water"))
    }

    @Test func thePickedWordIsSpokenAndLearned() {
        let composer = Composer(store: InMemoryVocabularyStore())
        #expect(composer.say(choice: WaveChoice(text: "water", isPhrase: false, pattern: [.dot, .dot])) == [.speak("water")])
        #expect(composer.sentence == ["water"])
        #expect(!composer.wordChoices().contains { $0.text == "water" }, "the word just said isn't offered again")
    }
}

/// The game through the whole engine: breaths in, picked words spoken.
@Suite struct WaveGameEngineTests {
    private func gameConfig(_ base: BreathTalkEngine.Config = .init(), breaths: Int = 2) -> BreathTalkEngine.Config {
        var config = base
        config.mode = .game
        config.game = WaveGame.Config(breathsPerWord: breaths)
        return config
    }

    private func spoken(_ events: [SourceEvent], config: BreathTalkEngine.Config) -> [String] {
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        _ = engine.start()
        return events.flatMap(engine.handle).compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    @Test func spacebarBreathsPickTwoWords() {
        // short·short = "Yes" (first round), then long·short = the third word after it ("help").
        var events: [SourceEvent] = []
        for (start, held) in [(0.0, 1.5), (4.0, 1.5), (9.0, 5.5), (18.0, 1.5)] {
            events.append(.activity(true, at: start))
            events.append(.breath(.direct(start: start, end: start + held)))
        }
        events.append(.tick(25))
        #expect(spoken(events, config: gameConfig(.directInput)) == ["Yes", "help"])
    }

    @Test func aPickBuzzesTheBand() {
        let engine = BreathTalkEngine(config: gameConfig(.directInput), composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        _ = engine.start()
        var out: [EngineOutput] = []
        for (start, held) in [(0.0, 1.5), (4.0, 1.5)] {
            out += engine.handle(.activity(true, at: start))
            out += engine.handle(.breath(.direct(start: start, end: start + held)))
        }
        #expect(out.contains(.effect(.buzz)))
        #expect(engine.game.choices.count == 4, "the next round is dealt right away")
    }

    @Test func theBallFollowsAHeldBreath() {
        let engine = BreathTalkEngine(config: gameConfig(.directInput), composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.activity(true, at: 1))
        _ = engine.handle(.tick(2))
        #expect(engine.ball == WaveGame.Ball(segment: 0, forming: 1, height: 1, leaning: .dot))
        _ = engine.handle(.tick(6))
        #expect(engine.ball.leaning == .dash)
    }

    @Test func theStartGuideFillsAsAHeldBreathGetsDeep() {
        let engine = BreathTalkEngine(config: gameConfig(.directInput), composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        #expect(engine.startDepth == 0, "waiting, no breath yet")
        _ = engine.handle(.activity(true, at: 1))
        _ = engine.handle(.tick(3))
        #expect(engine.startDepth == 0.5, "2 s of the 4 s hold")
        _ = engine.handle(.tick(7))
        #expect(engine.startDepth == 1, "deep enough, held past 4 s")
        let out = engine.handle(.breath(.direct(start: 1, end: 7)))
        #expect(out.contains(.game(.started)))
        #expect(engine.startDepth == nil, "nothing to guide once started")
    }

    @Test func theBallRidesTheTraceBetweenBeats() {
        var config = gameConfig()
        config.detector.fixedSigma = 1
        config.signal = .fixed(.hr)
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        // Resting heart rate, then the start of a deliberate breath's climb, once a second like the band's `hr`.
        let bpm: (Int) -> Double = { $0 <= 40 ? 70 : 70 + 1.5 * Double($0 - 40) }
        for second in 0...43 { _ = engine.handle(.sample(.hr(time: Double(second), bpm: bpm(second)))) }
        var heights = [engine.ball.height]
        for tick in [43.25, 43.5, 43.75, 44.0] {
            _ = engine.handle(.tick(tick))
            heights.append(engine.ball.height)
        }
        #expect(zip(heights, heights.dropFirst()).allSatisfy { $0 < $1 }, "it climbs between beats instead of waiting: \(heights)")
        _ = engine.handle(.sample(.hr(time: 44, bpm: bpm(44))))
        #expect(engine.ball.height == heights.last, "the next beat doesn't jolt it: it shows the trace a little back, where the points are in")
        _ = engine.handle(.tick(46))
        let held = engine.ball.height
        _ = engine.handle(.tick(47))
        #expect(held > heights.last! && engine.ball.height == held, "with no new beat it stops at the newest point instead of guessing past it")
    }

    @Test func theBallGoesUpOnTheInhaleAndDownOnTheExhale() {
        var config = gameConfig()
        config.detector.fixedSigma = 1
        config.signal = .fixed(.hr)
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        _ = engine.start()
        // Resting, then slow breathing: heart rate swings 3 bpm over and under rest, 5 s in and 5 s out.
        let bpm: (Double) -> Double = { $0 <= 40 ? 70 : 70 + 3 * sin(2 * .pi * ($0 - 40) / 10) }
        var heights: [Double] = []
        for tick in stride(from: 0.0, through: 70, by: 0.05) {
            let second = tick.rounded()
            if abs(tick - second) < 1e-9 { _ = engine.handle(.sample(.hr(time: second, bpm: bpm(second)))) }
            _ = engine.handle(.tick(tick))
            if tick >= 45 { heights.append(engine.ball.height) }
        }
        #expect(heights.max()! > 0.3, "it rises over the lane on the inhale: max \(heights.max()!)")
        #expect(heights.min()! < -0.3, "it sinks under the lane on the exhale instead of parking on it: min \(heights.min()!)")
        #expect(heights.allSatisfy { BreathTalkEngine.ballRange.contains($0) })
        let step = zip(heights, heights.dropFirst()).map { abs($1 - $0) }.max()!
        #expect(step < 0.05, "it glides between ticks: largest step \(step)")
    }

    @Test func theBallSlidesAlongTheHillOnlyOnceItVisiblyRises() throws {
        var config = gameConfig()
        config.detector.fixedSigma = 1
        config.signal = .fixed(.hr)
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        let bpm: (Int) -> Double = { $0 <= 40 ? 70 : 70 + 1.5 * Double($0 - 40) }
        var second = 0
        while engine.pipeline.detector.pendingSince == nil {
            _ = engine.handle(.sample(.hr(time: Double(second), bpm: bpm(second))))
            second += 1
        }
        let since = try #require(engine.pipeline.detector.pendingSince)
        #expect(engine.ball.forming == nil, "the shown trace hasn't reached the rise yet")
        _ = engine.handle(.tick(since + 2))
        #expect(abs(try #require(engine.ball.forming) - 0.25) < 1e-9, "it counts from where the shown trace is")
    }

    @Test func onlyTheGameCountsBreathsAtTheirPeak() {
        #expect(BreathTalkEngine(config: gameConfig()).pipeline.detector.config.reportAtPeak)
        #expect(!BreathTalkEngine().pipeline.detector.config.reportAtPeak, "Morse's letter gap counts from the breath's end")
        var width = gameConfig()
        width.heartRateClassifier = SymbolClassifier(feature: .width, cutoff: 4.5)
        #expect(!BreathTalkEngine(config: width).pipeline.detector.config.reportAtPeak, "width needs the whole breath")
    }

    @Test func aShortBreathNeverStartsTheGame() throws {
        // Even with the bar at the detection threshold itself, short breaths from the band only say "not started".
        var config = gameConfig()
        config.deepBreathFactor = 1
        let source = try ScriptedSource(script: "[....] [....]", engine: gameConfig())
        let engine = BreathTalkEngine(config: config)
        var notStarted = 0
        for event in source.allEvents() {
            for output in engine.handle(event) { if case .game(.notStarted) = output { notStarted += 1 } }
        }
        #expect(notStarted >= 8)
        #expect(!engine.game.started)
    }

    @Test(arguments: 1...3)
    func generatedHeartbeatsPickTwoWords(seed: UInt64) throws {
        let source = try ScriptedSource(script: "[..] [-.]", seed: seed, engine: gameConfig())
        #expect(spoken(source.allEvents(), config: gameConfig()) == ["Yes", "help"])
    }

    @Test func generatedHeartbeatsPickFromEight() throws {
        let source = try ScriptedSource(script: "[...] [-.-]", engine: gameConfig(breaths: 3))
        #expect(spoken(source.allEvents(), config: gameConfig(breaths: 3)) == ["Yes", "doctor"])
    }
}

/// Reply rounds: the reply server's menu dealt as Word Waves lines, settled by the server.
@Suite struct WaveGameReplyTests {
    let cards = [ReplyState.Card(code: "..", text: "Water, please."), ReplyState.Card(code: ".-", text: "Juice, please."),
                 ReplyState.Card(code: "-.", text: "Neither."), ReplyState.Card(code: "--", text: "Later.")]
    let six = entries(["yes", "no", "water", "pain", "help", "nurse"])

    @Test func theLinesAreTheServersCodes() {
        var game = WaveGame()
        _ = game.deal(six, now: 0)
        _ = game.start(now: 0)
        let round = game.dealReplies(menuID: "m1", cards: cards.reversed(), transcript: "Water or juice?", now: 1)
        guard case .round(let choices, 0, nil) = round else { Issue.record("no round"); return }
        #expect(choices.map(\.text) == ["Later.", "Neither.", "Juice, please.", "Water, please."])
        #expect(choices.map(\.code) == ["--", "-.", ".-", ".."], "each card keeps its own code, whatever the order")
        #expect(game.replyMenu == "m1")
        #expect(game.replyTranscript == "Water or juice?")
    }

    @Test func cardsThatCantBeLinesAreRefused() {
        var game = WaveGame()
        #expect(game.dealReplies(menuID: "m", cards: [], transcript: nil, now: 0) == nil)
        #expect(game.dealReplies(menuID: "m", cards: [.init(code: "..", text: "a"), .init(code: ".", text: "b")], transcript: nil, now: 0) == nil)
        #expect(game.dealReplies(menuID: "m", cards: [.init(code: "..", text: "a"), .init(code: "..", text: "b")], transcript: nil, now: 0) == nil)
        #expect(game.dealReplies(menuID: "m", cards: [.init(code: "ab", text: "a")], transcript: nil, now: 0) == nil)
        var challenge = WaveGame(config: .init(challenge: true))
        #expect(challenge.dealReplies(menuID: "m", cards: cards, transcript: nil, now: 0) == nil, "practice never shows replies")
    }

    @Test func twoBreathsPreviewAndOnlyTheServerConfirms() {
        var game = WaveGame()
        _ = game.dealReplies(menuID: "m1", cards: cards, transcript: nil, now: 0)
        #expect(game.receive(long, at: 2, deep: true) == [.started])
        #expect(game.receive(short, at: 5) == [.step(short, remaining: [0, 1])])
        let juice = WaveChoice(text: "Juice, please.", isPhrase: true, pattern: [.dot, .dash])
        #expect(game.receive(long, at: 12) == [.step(long, remaining: [1]), .preview(juice)])
        #expect(game.previewed == 1)
        #expect(game.receive(short, at: 18) == [.replyBreath(short)], "the confirming breath goes to the server")
        #expect(game.previewed == 1, "nothing changes until the server answers")
        #expect(game.resolveReply(.confirmed("Water, please."), now: 19).isEmpty, "never a reply the ball didn't reach")
        #expect(game.resolveReply(.confirmed("Juice, please."), now: 19) == [.picked(juice, hit: nil)])
        #expect(game.replyMenu == nil)
        #expect(game.choices.isEmpty)
    }

    @Test func aRestartGoesBackToTheSameReplies() {
        var game = WaveGame()
        _ = game.dealReplies(menuID: "m1", cards: cards, transcript: nil, now: 0)
        _ = game.receive(long, at: 2, deep: true)
        _ = game.receive(short, at: 5)
        _ = game.receive(short, at: 10)
        #expect(game.resolveReply(.restart, now: 15) == [.reset])
        #expect(game.breaths.isEmpty)
        #expect(game.previewed == nil)
        #expect(game.choices.map(\.text) == cards.map(\.text))
        #expect(game.started, "a restart doesn't need another deep breath")
        #expect(game.resolveReply(.restart, now: 16).isEmpty, "nothing to restart")
    }

    @Test func aReplyRoundWaitsOnTheServerNotTheTimers() {
        var game = WaveGame(timing: .direct)
        _ = game.dealReplies(menuID: "m1", cards: cards, transcript: nil, now: 0)
        #expect(game.tick(now: 100, pending: false).isEmpty, "no paging")
        _ = game.receive(long, at: 100.5, deep: true)
        _ = game.receive(short, at: 101)
        #expect(game.tick(now: 200, pending: false).isEmpty, "no step timeout: the server's selection timeout resets")
        #expect(game.refreshRemaining(now: 200) == nil)
        #expect(game.stepRemaining(now: 200) == nil)
        #expect(game.breaths == [.dot])
    }

    @Test func anEndedMenuGoesBackToWords() {
        let engine = BreathTalkEngine(config: { var c = BreathTalkEngine.Config.directInput; c.mode = .game; return c }(),
                                      composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        let words = engine.game.choices.map(\.text)
        let state = ReplyState(event: "menu_opened", phase: "ready", menu_id: "m1", responses: cards, transcript: "Thirsty?")
        #expect(engine.dealReplies(state).count == 1)
        #expect(engine.game.choices.map(\.text) == cards.map(\.text))
        #expect(engine.dealReplies(state).isEmpty, "one reply round at a time")
        let out = engine.resolveReply(.ended)
        #expect(!out.contains { if case .effect(.speak) = $0 { true } else { false } }, "an ended menu says nothing")
        #expect(engine.game.replyMenu == nil)
        #expect(engine.game.choices.map(\.text) == words)
    }

    @Test func aConfirmedReplyIsSaidLikeAPickedWord() {
        let engine = BreathTalkEngine(config: { var c = BreathTalkEngine.Config.directInput; c.mode = .game; return c }(),
                                      composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        _ = engine.dealReplies(ReplyState(event: "menu_opened", phase: "ready", menu_id: "m1", responses: cards))
        var out: [EngineOutput] = []
        for (start, held) in [(1.0, 4.5), (7.0, 1.5), (11.0, 1.5)] {
            out += engine.handle(.activity(true, at: start))
            out += engine.handle(.breath(.direct(start: start, end: start + held)))
        }
        #expect(out.contains(.game(.preview(WaveChoice(text: "Water, please.", isPhrase: true, pattern: [.dot, .dot])))))
        #expect(!out.contains { if case .effect(.speak) = $0 { true } else { false } }, "a preview says nothing")
        let said = engine.resolveReply(.confirmed("Water, please."))
        #expect(said.contains(.effect(.speak("Water, please."))))
        #expect(said.contains(.effect(.buzz)))
        #expect(engine.game.replyMenu == nil && engine.game.choices.count == 4, "the next round is vocabulary words")
    }

    @Test func breathsBeforeTheDeepOneDontCount() {
        var game = WaveGame()
        _ = game.dealReplies(menuID: "m1", cards: cards, transcript: nil, now: 0)
        #expect(game.receive(short, at: 2) == [.notStarted(short)], "a breath already on its way picks nothing")
        #expect(game.receive(long, at: 6) == [.notStarted(long)], "a long breath isn't a deep one")
        #expect(game.breaths.isEmpty && !game.started)
        #expect(game.receive(short, at: 10, deep: true) == [.started], "the deep breath itself isn't a reply breath")
        #expect(game.breaths.isEmpty)
        #expect(game.receive(short, at: 14) == [.step(short, remaining: [0, 1])])
        _ = game.resolveReply(.ended, now: 15)
        _ = game.dealReplies(menuID: "m2", cards: cards, transcript: nil, now: 16)
        #expect(!game.started, "every new menu waits for its own deep breath")
    }

    @Test func aLongHoldStartsTheRepliesAndBuzzes() {
        let engine = BreathTalkEngine(config: { var c = BreathTalkEngine.Config.directInput; c.mode = .game; return c }(),
                                      composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        _ = engine.dealReplies(ReplyState(event: "menu_opened", phase: "ready", menu_id: "m1", responses: cards))
        _ = engine.handle(.activity(true, at: 1))
        let held = engine.handle(.breath(.direct(start: 1, end: 3.5)))
        #expect(held.contains { if case .game(.notStarted) = $0 { true } else { false } }, "2.5 s is long, not deep")
        #expect(!engine.game.started)
        _ = engine.handle(.activity(true, at: 5))
        let deep = engine.handle(.breath(.direct(start: 5, end: 9.5)))
        #expect(deep.contains(.game(.started)))
        #expect(deep.contains(.effect(.buzz)), "the band buzzes so the start is felt")
        #expect(engine.game.started && engine.game.breaths.isEmpty)
    }

    @Test func aWordPartWayKeepsItsRound() {
        let engine = BreathTalkEngine(config: { var c = BreathTalkEngine.Config.directInput; c.mode = .game; return c }(),
                                      composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        _ = engine.start()
        _ = engine.handle(.activity(true, at: 0))
        _ = engine.handle(.breath(.direct(start: 0, end: 1.5)))
        #expect(engine.dealReplies(ReplyState(event: "menu_opened", phase: "ready", menu_id: "m1", responses: cards)).isEmpty)
        #expect(engine.game.replyMenu == nil)
    }
}

