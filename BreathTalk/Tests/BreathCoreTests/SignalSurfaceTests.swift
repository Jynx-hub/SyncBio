import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink
@testable import BreathView

/// The signal checks as the screens see them: the warning line, the web state, the phone's Talk screen.
@Suite struct SignalSurfaceTests {
    /// An engine that settled on clean beats, then lost the band for 15 s.
    private func engineThatLostTheBand() -> BreathTalkEngine {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var t = 1.0
        while t < 60 {
            _ = engine.handle(.sample(.bbi(time: t, ms: 800)))
            t += 0.8
        }
        _ = engine.handle(.tick(75))
        return engine
    }

    @Test func aStoppedBandHoldsAndEveryScreenSaysSo() throws {
        let engine = engineThatLostTheBand()
        #expect(!engine.isSettling)
        #expect(engine.isHolding)
        #expect(engine.signalWarning == "Weak signal: adjust the band")
        #expect(ScreenState(engine: engine, lastSpoken: nil).signal == "Weak signal: adjust the band")
        let state = LiveViewModel(label: "t", source: .sim).state(engine)
        #expect(state.signal?.state == "holding")
        #expect((state.signal?.beatGapSeconds ?? 0) > 10)
    }

    @Test func olderPayloadsStillDecode() throws {
        // A phone or page from before the signal checks: no `signal`, no `confidence`, no `snrUnknown`.
        let screen = try JSONDecoder().decode(ScreenState.self, from: Data(#"{"symbols":"","word":"","said":[],"ready":true}"#.utf8))
        #expect(screen.signal == nil)
        let breath = try JSONDecoder().decode(ViewBreath.self, from: Data(
            #"{"t":1,"start":0,"end":1,"kind":"dot","uncertain":false,"measure":1,"width":1,"peak":5,"origin":"detected","text":""}"#.utf8))
        #expect(breath.confidence == nil)
        let quality = try JSONDecoder().decode(ViewQuality.self, from: Data(#"{"level":"good","bad":false}"#.utf8))
        #expect(quality.snrUnknown == nil)
    }

    @Test func cleanEngineHasNoWarning() {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var t = 1.0
        while t < 40 {
            _ = engine.handle(.sample(.bbi(time: t, ms: 800)))
            t += 0.8
        }
        #expect(engine.signalWarning == nil)
        #expect(LiveViewModel(label: "t", source: .sim).state(engine).signal?.state == "reading")
    }
}
