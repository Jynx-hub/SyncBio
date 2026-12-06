import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink
@testable import BreathView

/// SNR 255 is the band's "no reading": it reads as unknown everywhere, and never as a good signal.
@Suite struct SNRTests {
    @Test func describesTheSentinelAsUnknown() {
        #expect(SNRReading.describe(255) == "unknown")
        #expect(SNRReading.describe(9.25) == "9.2 dB")
        #expect(SNRReading.describe(nil) == "–")
        #expect(SessionInspector.snrSentinel == SNRReading.unknown)
    }

    @Test func qualityGateIgnoresTheSentinel() {
        var gate = QualityGate()
        gate.recordBeat(time: 0)
        gate.recordSNR(time: 0, db: 3)
        #expect(gate.level(at: 1) == .bad)
        // 255 is no reading: the level rests on the beats, as with no SNR at all, never on the number 255.
        gate.recordSNR(time: 1, db: 255)
        #expect(gate.level(at: 1.5) == .good)
        #expect(gate.lastSNR == nil)
        #expect(gate.snrUnknown(at: 1.5))
        gate.recordSNR(time: 2, db: 9)
        #expect(!gate.snrUnknown(at: 2.5))
        #expect(gate.level(at: 2.5) == .good)
    }

    @Test func statusLineSaysUnknown() {
        var session = LiveSession()
        _ = session.receive(.snr(t: 1_764_900_000, db: 255), at: 1.4)
        #expect(session.statusLine(peer: "p").hasSuffix("SNR unknown"))
    }

    @Test func liveViewMarksUnknownSNR() {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.sample(.bbi(time: 1, ms: 900)))
        _ = engine.handle(.sample(.snr(time: 1.5, db: 255)))
        let state = LiveViewModel(label: "t", source: .sim).state(engine)
        #expect(state.quality.snrDb == nil)
        #expect(state.quality.snrUnknown == true)
    }
}
