import Foundation
import Testing
@testable import BreathCore

/// Beat coverage and the 0…1 confidence each breath carries.
@Suite struct ConfidenceTests {
    @Test func coverageOfBeatsAndReadings() {
        var coverage = BeatCoverage()
        #expect(coverage.coverage(from: 0, to: 10) == 0)
        // Beats every second, each covering the second before it, with 3 s missing in the middle.
        for t in [1.0, 2, 3, 4, 8, 9, 10] { coverage.record(time: t, covering: 1) }
        #expect(abs((coverage.coverage(from: 0, to: 10) ?? 0) - 0.7) < 1e-9)
        #expect(coverage.longestGap(from: 0, to: 10) == 3)
        // A gap at the end of the window counts, so a band that stopped shows one.
        #expect(coverage.longestGap(from: 0, to: 16) == 6)
        #expect(coverage.lastTime == 10)
        // An out-of-order beat fills its hole.
        coverage.record(time: 7, covering: 3)
        #expect(coverage.coverage(from: 0, to: 10) == 1)
        #expect(coverage.spans.count == 1)
        coverage.reset()
        #expect(coverage.lastTime == nil)
    }

    @Test func scoreBoundaries() {
        #expect(BreathConfidence.score(coverage: 1, longestGap: 0.8, margin: 3) == 1)
        #expect(BreathConfidence.score(coverage: 0.4, longestGap: 0.8, margin: 3) == 0)
        #expect(BreathConfidence.score(coverage: 1, longestGap: 8, margin: 3) == 0)
        // A peak just at the threshold takes a quarter off.
        #expect(BreathConfidence.score(coverage: 1, longestGap: 1, margin: 1) == 0.75)
        #expect(BreathConfidence.score(coverage: 0.65, longestGap: 5, margin: 2.5) == 0.25)
    }

    @Test func pipelineBreathsCarryAConfidence() throws {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var breaths: [BreathEvent] = []
        for event in try ScriptedSource(script: "HI", physiology: .init(), seed: 1).allEvents() {
            for case .symbol(_, let breath) in engine.handle(event) { breaths.append(breath) }
        }
        #expect(breaths.count == 6)
        // Clean simulated beats: every breath is fully trusted, or close to it.
        #expect(breaths.allSatisfy { ($0.confidence ?? 0) >= 0.8 })
    }

    @Test func directBreathsScoreOne() {
        #expect(BreathEvent.direct(start: 0, end: 1.5).confidence == 1)
    }
}
