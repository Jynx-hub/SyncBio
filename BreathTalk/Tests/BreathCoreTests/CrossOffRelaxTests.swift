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
}
