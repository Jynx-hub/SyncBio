import Foundation

extension BreathTalkEngine {
    /// Whether the detector confirms peaks early (`BreathEventDetector.earlyConfirm`): only in a started scan or
    /// cross-off game, where only whether a breath happened (and when it began) matters. Morse, code select and the deep breath that starts the game
    /// (or a reply round) still measure the breath, so they keep waiting for the trace to fall.
    var confirmsScanEarly: Bool {
        config.scanEarlyConfirm && config.mode == .game && (config.game.select == .scan || config.game.select == .crossoff)
            && game.started
    }
}
