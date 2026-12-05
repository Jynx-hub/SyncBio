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

    @Test func replayRunsTheSameEngine() throws {
        let simulation = try BreathSimulation.run(script: "HI", seed: 1)
        let samples = simulation.events.compactMap { if case .sample(let s) = $0 { s } else { nil } }
        let replay = ReplaySource(name: "sim.csv", samples: samples)
        #expect(spoken(replay.allEvents()) == ["hi"])
    }
}
