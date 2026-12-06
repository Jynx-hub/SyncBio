import Foundation

extension WaveGame {
    /// Scan: the choice a breath that began at `startedAt` picks (the lookup `receiveScan` makes), or nil before the
    /// game starts or when it began before these choices appeared.
    public func scanChoice(startedAt: Double) -> Int? {
        guard config.select == .scan, started, !choices.isEmpty else { return nil }
        return cursor?.option(at: startedAt - timing.scanLookback)
    }
}

extension BreathTalkEngine {
    /// A started scan game's word round: the choice the breath forming now will pick, from the sample the detector opens
    /// a candidate (`BreathEventDetector.pendingSince`) until the breath counts, falls back under the low threshold,
    /// or its peak goes unconfirmed too long (`isLate`: sitting up, a lasting rise). Display only: it never picks.
    /// Off for Morse, code select, an unstarted game (so the deep start breath), Hold/keys and reply rounds.
    public var scanReading: Int? {
        guard config.mode == .game, config.game.select == .scan, game.started, game.replyMenu == nil,
              inhaleStartedAt == nil, !pipeline.detector.isLate,
              let since = pipeline.detector.pendingSince else { return nil }
        return game.scanChoice(startedAt: since)
    }
}
