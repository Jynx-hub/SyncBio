import Testing
@testable import BreathCore

/// Which heart-rate source feeds the detector, and the per-second heart-rate path end to end.
@Suite struct SignalSelectionTests {
    private func spoken(_ events: [SourceEvent], config: BreathTalkEngine.Config = .init()) -> [String] {
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        return events.flatMap(engine.handle).compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    private func heartRateOnly(_ script: String, seed: UInt64 = 1) throws -> [SourceEvent] {
        var physiology = SyntheticPhysiology.Config()
        physiology.streams = [.hr]
        return try ScriptedSource(script: script, physiology: physiology, seed: seed).allEvents()
    }

    @Test func prefersBeatsThenHeartRate() {
        var selector = SignalSelector()
        // Beats and heart rate both arrive about once a second: beats win once the warm-up has passed.
        var t = 0.0
        while t < 4 {
            selector.observe(.bbi, at: t)
            selector.observe(.hr, at: t + 0.5)
            t += 1
        }
        #expect(selector.active == .bbi)
        // Beats stop; heart rate keeps coming. The switch waits out the hold time, then goes to heart rate.
        var switchedAt: Double?
        while t < 30 {
            if selector.observe(.hr, at: t) == .hr, switchedAt == nil { switchedAt = t }
            t += 1
        }
        let at = switchedAt ?? .infinity
        #expect(selector.active == .hr)
        // Beats fall under 0.5/s about 6 s after the last one, then 5 s of hold.
        #expect(at >= 9 && at <= 14)
    }

    @Test func aShortDropoutDoesNotSwitch() {
        var selector = SignalSelector()
        var t = 0.0
        // Beats at 1/s with a 4 s hole, heart rate throughout: the hole is shorter than the hold, so beats stay.
        while t < 40 {
            if !(20..<24).contains(t) { selector.observe(.bbi, at: t) }
            selector.observe(.hr, at: t + 0.5)
            #expect(t < 4 || selector.active == .bbi)
            t += 1
        }
    }

    @Test func aFixedSignalIgnoresTheOthers() {
        var pipeline = BreathPipeline(signal: .fixed(.hr))
        #expect(pipeline.activeSignal == .hr)
        for i in 0..<100 { _ = pipeline.ingest(.bbi(time: Double(i) * 0.9, ms: 900)) }
        #expect(pipeline.activeSignal == .hr)
        #expect(pipeline.cleaner.acceptedCount == 0)
        #expect(pipeline.detector.trace.isEmpty)
    }

    @Test func heartRateAloneKeepsTheSignalGood() {
        var pipeline = BreathPipeline()
        _ = pipeline.ingest(.snr(time: 0, db: 9))
        for i in 0..<60 { _ = pipeline.ingest(.hr(time: Double(i), bpm: 66 + Double(i % 3))) }
        #expect(pipeline.activeSignal == .hr)
        #expect(pipeline.quality.level(at: 59.5) == .good)
        #expect(pipeline.hrCleaner.acceptedCount > 50)
        #expect(pipeline.detector.trace.count > 100)  // 10 Hz grid
    }

    @Test func theEngineReportsTheSourceAndUsesTheHeartRateGaps() {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var changes: [HeartSignal] = []
        for i in 0..<10 {
            for case .signalChanged(let signal) in engine.handle(.sample(.hr(time: Double(i), bpm: 70))) { changes.append(signal) }
        }
        #expect(changes == [.hr])
        #expect(engine.decoder.config.letterGap == MorseDecoder.Config.perSecondHeartRate.letterGap)
    }

    @Test func heartRateAloneSpellsHi() throws {
        #expect(spoken(try heartRateOnly("HI")) == ["hi"])
    }

    @Test func heartRateAloneSpeaksAShortcutAndKeepsSpelling() throws {
        #expect(spoken(try heartRateOnly("W{PAUSE 20}")) == ["I need water"])
        #expect(spoken(try heartRateOnly("WA")) == ["wa"])
        #expect(!spoken(try heartRateOnly("W{PAUSE 6}A")).contains("I need water"))
    }

    @Test func heartRateAloneSendsSOS() throws {
        #expect(spoken(try heartRateOnly("{SOS}")) == [PhraseBoard.emergency, PhraseBoard.emergency])
    }

    @Test func autoFallsBackToHeartRateWhenBeatsStop() throws {
        var physiology = SyntheticPhysiology.Config()
        physiology.streams = [.bbi, .hr]
        let events = try ScriptedSource(script: "E", physiology: physiology).allEvents()
        // The band stops sending beats 20 s in; its heart rate keeps coming.
        let dropped = events.filter { if case .sample(.bbi(let t, _)) = $0 { t < 20 } else { true } }
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var changes: [HeartSignal] = []
        for event in dropped {
            for case .signalChanged(let signal) in engine.handle(event) { changes.append(signal) }
        }
        #expect(changes == [.bbi, .hr])
        #expect(engine.pipeline.activeSignal == .hr)
    }
}
