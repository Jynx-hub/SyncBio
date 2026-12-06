import Testing
@testable import BreathCore

/// Whole-model checks: breaths in, spoken words out.
@Suite struct EndToEndTests {
    private func spoken(_ events: [SourceEvent], config: BreathTalkEngine.Config = .init()) -> [String] {
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        return events.flatMap(engine.handle).compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    private func simulate(_ script: String, noise: Double = 1, seed: UInt64 = 1) throws -> [String] {
        var physiology = SyntheticPhysiology.Config()
        physiology.noise = noise
        return spoken(try ScriptedSource(script: script, physiology: physiology, seed: seed).allEvents())
    }

    // Phase 1 gate, on generated heartbeats through the real detector (typical noise).
    @Test func spellsHi() throws { #expect(try simulate("HI") == ["hi"]) }
    @Test func shortcutSpeaksAPhrase() throws { #expect(try simulate("W") == ["I need water"]) }
    @Test func acceptTakesASuggestion() throws { #expect(try simulate("WA{ACCEPT}") == ["water"]) }
    @Test func spellsHelp() throws { #expect(try simulate("HELP") == ["help"]) }

    @Test(arguments: 1...5)
    func cleanSignalSpellsHelloEveryTime(seed: UInt64) throws {
        #expect(try simulate("HELLO", noise: 0, seed: seed) == ["hello"])
    }

    @Test func spacebarBreathsSpeakAPhrase() {
        // W = .-- held directly: a 1.5 s dot and two 5.5 s dashes, each followed by a relaxed exhale.
        var events: [SourceEvent] = []
        for (start, held) in [(0.0, 1.5), (4.0, 5.5), (13.0, 5.5)] {
            events.append(.activity(true, at: start))
            events.append(.breath(.direct(start: start, end: start + held)))
        }
        var t = 19.0
        while t < 40 {
            events.append(.tick(t))
            t += 0.1
        }
        #expect(spoken(events, config: .directInput) == ["I need water"])
    }

    @Test(arguments: [BreathTalkEngine.Mode.morse, .game])
    func theBandCuesTheStartOnceItSettles(mode: BreathTalkEngine.Mode) throws {
        let simulation = try BreathSimulation.run(script: "HI", seed: 1)
        var config = BreathTalkEngine.Config()
        config.mode = mode
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        var cues: [Double] = [], firstBreath: Double?
        for event in simulation.events {
            let wasSettling = engine.pipeline.detector.sigma == nil
            for output in engine.handle(event) {
                if output == .effect(.cueStart) {
                    #expect(wasSettling && !engine.isSettling, "the cue comes on the sample that ends settling")
                    cues.append(engine.now)
                }
                if case .symbol = output, firstBreath == nil { firstBreath = engine.now }
            }
        }
        #expect(cues.count == 1)
        let start = try #require(simulation.events.first.map(Playback.time(of:)))
        #expect(try #require(cues.first) - start >= engine.pipeline.detector.config.settleSeconds)
        #expect(try #require(cues.first) <= (try #require(firstBreath)))
    }

    @Test func aCarriedOnPipelineStartsTheGameSettled() throws {
        let simulation = try BreathSimulation.run(script: "HI", seed: 1)
        var config = BreathTalkEngine.Config()
        config.mode = .game
        // The band streams before any game: its pipeline settles on its own, in the background.
        var pipeline = BreathTalkEngine.makePipeline(config: config)
        let start = try #require(simulation.events.first.map(Playback.time(of:)))
        var settledAt: Double?
        for case .sample(let sample) in simulation.events where settledAt == nil {
            _ = pipeline.ingest(sample)
            if pipeline.detector.sigma != nil { settledAt = sample.time }
        }
        #expect(try #require(settledAt) - start >= pipeline.detector.config.settleSeconds)
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()), pipeline: pipeline)
        #expect(!engine.isSettling)
        let outputs = engine.handle(.tick(try #require(settledAt)))
        #expect(!outputs.contains(.effect(.cueStart)), "settled before the game: nothing to wait for, no cue")
        #expect(!engine.game.choices.isEmpty)
        // Still settling: the new game waits for it, and cues the start when it ends.
        var early = BreathTalkEngine.makePipeline(config: config)
        _ = early.ingest(.hr(time: start, bpm: 70))
        let waiting = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()), pipeline: early)
        #expect(waiting.isSettling)
        #expect(BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore())).isSettling == false)
    }

    @Test func nothingToSettleNoCue() {
        var config = BreathTalkEngine.Config()
        config.detector.fixedSigma = 1
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        let outputs = (0..<600).flatMap { engine.handle(.sample(.hr(time: Double($0) * 0.1, bpm: 70))) }
        #expect(!outputs.contains(.effect(.cueStart)))
        let timed = BreathTalkEngine(config: .directInput, composer: Composer(store: InMemoryVocabularyStore()))
        #expect(!(0..<600).flatMap { timed.handle(.tick(Double($0) * 0.1)) }.contains(.effect(.cueStart)))
    }

    @Test func replayRunsTheSameEngine() throws {
        let simulation = try BreathSimulation.run(script: "HI", seed: 1)
        let samples = simulation.events.compactMap { if case .sample(let s) = $0 { s } else { nil } }
        let replay = ReplaySource(name: "sim.csv", samples: samples)
        #expect(spoken(replay.allEvents()) == ["hi"])
    }

    // Gate G2: a shortcut and a pause speak the phrase; another breath keeps spelling.

    /// Each spoken phrase with the engine time it was spoken, for a script's simulated user.
    private func speeches(_ script: String, seed: UInt64 = 1) throws -> (spoken: [(String, Double)], letters: [Double]) {
        let simulation = try BreathSimulation.run(script: script, seed: seed)
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var spoken: [(String, Double)] = [], letters: [Double] = []
        for event in simulation.events {
            for output in engine.handle(event) {
                if case .effect(.speak(let text)) = output { spoken.append((text, engine.now)) }
                if case .decoded(.letter) = output { letters.append(engine.now) }
            }
        }
        return (spoken, letters)
    }

    @Test func wThenAPauseSpeaksWaterBeforeThePauseEnds() throws {
        let run = try speeches("W{PAUSE 12}")
        #expect(run.spoken.map(\.0) == ["I need water"])
        // The simulated user reacts 0.8 s after the letter shows, then stays still for 12 s.
        let letter = try #require(run.letters.first), speech = try #require(run.spoken.first?.1)
        #expect(speech < letter + 0.8 + 12, "spoken during the pause, not after it")
    }

    @Test func wThenAnotherBreathKeepsSpelling() throws {
        let run = try speeches("WA")
        #expect(run.letters.count == 2)
        #expect(run.spoken.map(\.0) == ["wa"])
    }

    /// The second breath starts ~6.8 s after "W" shows, inside the window the screen promises (~7.5 s on beats).
    /// Before the phrase gap, the phrase could fire while that breath was still being detected.
    @Test(arguments: 1...10)
    func aLateSecondBreathStillKeepsSpelling(seed: UInt64) throws {
        let run = try speeches("W{PAUSE 6}A", seed: seed)
        #expect(!run.spoken.map(\.0).contains("I need water"))
        #expect(run.spoken.count == 1, "one word, spelled")
    }

    @Test func replaySpeaksWaterAndKeepsSpelling() throws {
        for (script, expected) in [("W{PAUSE 12}", ["I need water"]), ("WA", ["wa"])] {
            let simulation = try BreathSimulation.run(script: script, seed: 1)
            let samples = simulation.events.compactMap { if case .sample(let s) = $0 { s } else { nil } }
            #expect(spoken(ReplaySource(name: "sim.csv", samples: samples).allEvents()) == expected)
        }
    }

    @Test func theCountdownPromisesOnlyWhatDetectionCanKeep() throws {
        let simulation = try BreathSimulation.run(script: "W", seed: 1)
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var countdowns: [BreathTalkEngine.PhraseCountdown] = []
        for event in simulation.events {
            _ = engine.handle(event)
            if let countdown = engine.phraseCountdown { countdowns.append(countdown) }
        }
        let first = try #require(countdowns.first)
        #expect(first.entry.text == "I need water")
        #expect(abs(first.speaksIn - 12) < 0.5, "19 s phrase gap, letter shown at 7 s")
        #expect(abs(first.startBreathWithin - 7.5) < 0.5)
        #expect(countdowns.allSatisfy { $0.startBreathWithin <= $0.speaksIn })
        #expect(engine.phraseCountdown == nil, "gone once spoken")
    }
}
