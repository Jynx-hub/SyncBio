import Foundation

extension BreathTalkEngine {
    /// What every screen shows while breaths can't be trusted: the settle waiting for steady beats, or a weak signal
    /// holding reads. Nil while all is well.
    public var signalWarning: String? {
        if isHolding { return "Weak signal: adjust the band" }
        if isSettling, pipeline.watch.isWaitingForSteadyBeats { return "Adjust the band: waiting for steady beats" }
        return nil
    }
}
