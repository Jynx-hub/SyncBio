import Foundation
import Testing
@testable import BreathCore

/// The first beat waits for heart rate to settle after the start (`relaxCrossOff`). On the band of 2026-12-06 heart rate
/// stayed over the low threshold for 20+ s after a deep breath, the round restarted at every tick ("holding", then
/// restarting), its beat never ran, and the breaths in that time were dropped as early.
@Suite struct CrossOffRelaxTests {
    private func startedGame() -> WaveGame {
        var config = WaveGame.Config(breathsPerWord: 2)
        config.select = .crossoff
        var game = WaveGame(config: config, timing: WaveGame.Timing.heartRate.beat(seconds: 5, grace: 3, lookback: 1.5))
        _ = game.deal(CrossOffOptions.make(suggested: []), now: 0)
        _ = game.start(now: 0)
        return game
    }

    @Test func theWaitEndsEvenIfHeartRateNeverFallsBack() {
        var game = startedGame()
        // "Relaxing" at every tick. Check mid-round (after the wait, before two holds pick the last option
        // and clear `started`, which hides `crossOff`).
        var mid: (openedAt: Double, open: Int, verdicts: Int)?
        for t in stride(from: 0.0, through: 30, by: 0.1) {
            game.relax(now: t)
            _ = game.tick(now: t, pending: true, formingSince: nil, level: nil)
            if t >= 16, mid == nil, let round = game.beats, game.started {
                mid = (round.openedAt, round.clock.open, game.verdicts.count)
            }
        }
        #expect(mid?.openedAt == 0)
        #expect((mid?.open ?? 0) >= 1, "the beat ran on past the wait instead of restarting")
        #expect((mid?.verdicts ?? 0) >= 1, "beats were judged")
        #expect(!game.started, "two hold beats pick the last option and wait for a start, instead of holding forever")
    }

    @Test func aBreathAfterTheWaitCountsInsteadOfBeingDroppedAsEarly() {
        var game = startedGame()
        for t in stride(from: 0.0, through: 10, by: 0.1) {
            game.relax(now: t)
            _ = game.tick(now: t, pending: true, formingSince: nil, level: nil)
        }
        _ = game.receive(Symbol(kind: .dot), at: 10.5, startedAt: 9.5)
        let counted = game.crossOff?.breaths.values.reduce(0, +) ?? 0
        #expect(counted == 1)
        #expect((game.crossOff?.late ?? 0) == 0)
    }

    @Test func theFirstSecondsStillWaitForTheTailOfTheStartBreath() {
        var game = startedGame()
        game.relax(now: 2)
        game.relax(now: 3)
        #expect(game.crossOff?.clock.windows.first?.from == 3, "the round restarted at the latest tick inside the wait")
        #expect(game.crossOff?.openedAt == 0)
    }

    /// After Go, `advance` used to call `hold`, which restarted the beat at every tick while the band was still
    /// settling, so the ring sat at a full 7 s beat and never counted down. Running the beat anyway scored every
    /// window as a hold (no baseline, so no breath can count). Beats now stay parked until settle ends.
    @Test func goDoesNotScoreBeatsWhileTheBandIsSettling() throws {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = .crossoff
        config.gameTiming.beatSeconds = 7
        config.watch.hold = false
        config.watch.startGate = false
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.sample(.ppg(time: 1, value: 0)))
        #expect(engine.isSettling)
        #expect(GoKey.press(engine).started)
        for t in stride(from: 1.1, through: 10.0, by: 0.1) {
            _ = engine.handle(.tick(t))
        }
        #expect(engine.isSettling && engine.game.started)
        #expect(engine.game.crossOffBeatsDeferred)
        #expect(engine.game.beats == nil, "the beat clock stays parked so holds aren't scored before a baseline")
        #expect(engine.game.verdicts.isEmpty)
        #expect(engine.game.beatRemaining(now: engine.now) == nil)
    }

    @Test func goStartsTheBeatClockWithNoBandSamples() throws {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = .crossoff
        config.gameTiming.beatSeconds = 7
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        #expect(!engine.isSettling)
        #expect(GoKey.press(engine).started)
        for t in stride(from: 0.1, through: 3.0, by: 0.1) {
            _ = engine.handle(.tick(t))
        }
        #expect(try #require(engine.game.beatRemaining(now: engine.now)) < 5)
    }

    @Test func goKeepsBeatsParkedWhenSamplesThenStopDuringSettle() throws {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = .crossoff
        config.gameTiming.beatSeconds = 7
        config.watch.hold = true
        config.watch.startGate = false
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.sample(.ppg(time: 1, value: 0)))
        #expect(GoKey.press(engine).started)
        // No further samples: still settling, so beats stay parked instead of scoring holds.
        for t in stride(from: 1.1, through: 5.0, by: 0.1) {
            _ = engine.handle(.tick(t))
        }
        #expect(engine.isSettling && engine.game.started && engine.game.crossOffBeatsDeferred)
        #expect(engine.game.beats == nil)
        #expect(engine.game.verdicts.isEmpty)
    }

    /// Once settle is done, a deferred Go opens beat 0 from that moment (a full beat), and a breath can count.
    @Test func deferredBeatsOpenFreshWhenSettleWouldEnd() throws {
        var config = WaveGame.Config(breathsPerWord: 2)
        config.select = .crossoff
        var game = WaveGame(config: config, timing: WaveGame.Timing.heartRate.beat(seconds: 5, grace: 3, lookback: 1.5))
        _ = game.deal(CrossOffOptions.make(suggested: []), now: 0)
        _ = game.start(now: 1)
        game.deferCrossOffBeats()
        #expect(game.started && game.crossOffBeatsDeferred && game.beats == nil)
        // Time passes during settle: the parked clock must not already be spent when it opens.
        game.startDeferredCrossOffBeats(now: 12)
        #expect(!game.crossOffBeatsDeferred)
        #expect(try #require(game.beatRemaining(now: 12)) > 4, "beat 0 opens fresh, not already spent")
        _ = game.tick(now: 14, pending: false, formingSince: nil, level: nil)
        // startedAt is mapped back by beatLookback (1.5 s), so it still lands in the beat that opened at 12.
        _ = game.receive(Symbol(kind: .dot), at: 14.2, startedAt: 13.8)
        #expect((game.crossOff?.breaths.values.reduce(0, +) ?? 0) == 1)
    }
}
