import Foundation

extension BreathTalkEngine {
    /// Whether the detector confirms peaks early (`BreathEventDetector.earlyConfirm`): only in a started scan game,
    /// where any breath picks the choice lit when it began. Morse, code select and the deep breath that starts the game
    /// (or a reply round) still measure the breath, so they keep waiting for the trace to fall.
    var confirmsScanEarly: Bool {
        config.scanEarlyConfirm && config.mode == .game && config.game.select == .scan && game.started
    }
}
