import Foundation
import BreathCore

extension Options {
    /// The signal checks' on/off switches, which take no value.
    static let signalFlags: Set<String> = ["no-start-gate", "no-settle-gap", "no-noisy-restart", "no-hold", "no-undo"]
}

extension BreathTalkCLI {
    /// The signal checks' switches, so each fix can be measured on its own (README › Signal checks).
    static func applySignal(_ options: inout Options, to config: inout BreathTalkEngine.Config) throws {
        if let cap = try options.double("threshold-cap") {
            guard cap.isFinite, cap >= 0 else { throw CLIError("--threshold-cap is in bpm, 0 for no cap") }
            config.detector.maxThresholdBpm = cap == 0 ? nil : cap
        }
        if options.flag("no-start-gate") { config.watch.startGate = false }
        if options.flag("no-settle-gap") { config.detector.settleGapSeconds = .infinity }
        if options.flag("no-noisy-restart") { config.detector.maxSettleSigma = nil }
        if options.flag("no-hold") { config.watch.hold = false }
        if options.flag("no-undo") { config.undo = nil }
        if let weak = try options.double("weak-coverage") {
            guard (0...1).contains(weak) else { throw CLIError("--weak-coverage is a share, 0–1") }
            config.watch.weakCoverage = weak
        }
        if let steady = try options.double("steady-coverage") {
            guard (0...1).contains(steady) else { throw CLIError("--steady-coverage is a share, 0–1") }
            config.watch.steadyCoverage = steady
        }
    }
}
