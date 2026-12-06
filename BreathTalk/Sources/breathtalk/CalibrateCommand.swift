import Foundation
import BreathCore
import BreathLink

/// `breathtalk calibrate --profile NAME [FILE.ndjson]`: settle, breathe normally, then a few big breaths, and save the
/// cross-off minimum peak between the two to the profile. Live by default, or a recorded session replayed silently.
/// Plain printed prompts, no display: the same loop as `profile learn`.
enum CalibrateCommand {
    @MainActor
    static func run(_ options: inout Options) async throws {
        guard let raw = options.string("profile") else { throw CLIError("calibrate needs --profile NAME: the profile it saves to") }
        let name = try ProfileCommand.validName(raw)
        let store = ProfileCommand.store(&options)
        _ = options.flag("mute")  // accepted for symmetry with live; calibration never speaks
        // The phone's band detection, unless the matching option says otherwise.
        let signalGiven = options.string("signal") != nil
        let capGiven = options.string("threshold-cap") != nil
        let weakGiven = options.string("weak-coverage") != nil
        var config = try BreathTalkCLI.engineConfig(&options)
        var phone = config
        CrossOffOptions.applyPhoneBandDetection(to: &phone)
        if !signalGiven { config.signal = phone.signal }
        if !capGiven { config.detector.maxThresholdBpm = phone.detector.maxThresholdBpm }
        if !weakGiven { config.watch.weakCoverage = phone.watch.weakCoverage }
        config.watch.hold = phone.watch.hold
        CrossOffOptions.applyCalibration(to: &config)

        let source: SignalSource
        var live: LiveSource?
        if let path = options.positional.first {
            let url = URL(fileURLWithPath: path)
            guard url.pathExtension == "ndjson" else { throw CLIError("calibrate replays a recorded session (.ndjson)") }
            try options.checkAllUsed()
            let text = try String(contentsOf: url, encoding: .utf8)
            source = SessionReplaySource(name: url.lastPathComponent, records: try SessionLog.read(text), speed: nil)
        } else {
            let liveSource = try LiveCommands.liveSource(&options)
            try options.checkAllUsed()
            LiveCommands.quitOnQ { liveSource.stop() }
            source = liveSource
            live = liveSource
        }
        defer { if live != nil { Terminal.restore() } }

        let timing = BigBreathCalibrationSession.Timing()
        print("calibrating \(name)'s big breath on \(source.label) (q quits)")
        print("The band is settling: breathe normally")
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        var session = BigBreathCalibrationSession(timing: timing)
        var step = ""
        var shown = -1
        for await event in source.events() {
            let outputs = engine.handle(event)
            let detector = engine.pipeline.detector
            // Measure only once the settle is over and the detector has a baseline and σ.
            let settling = engine.isSettling || detector.sigma == nil || detector.thresholdHigh == nil
            session.update(now: engine.now, settling: settling, outputs: outputs, formingPeak: engine.crossOffFormingPeak)
            let (key, prompt, remaining) = describe(session.phase, timing: timing)
            if key != step {
                step = key
                shown = -1
                if let prompt { print(prompt) }
            }
            if let remaining {
                let second = Int(remaining.rounded(.up))
                if second != shown, second > 0 {
                    shown = second
                    print("  \(second)")
                }
            }
            if case .done = session.phase {
                live?.stop()
                break
            }
        }

        guard case .done(let result) = session.phase else {
            if let failure = live?.failure { throw CLIError(failure) }
            print("calibration didn't finish (\(step.isEmpty ? "still settling" : step)); keeping \(fmt(CrossOffOptions.defaultMinPeak))")
            return
        }
        let big = result.bigLevel.map(fmt) ?? "none"
        guard result.calibrated else {
            let suggestion = result.suggested.map { ", suggested \(fmt($0))" } ?? ""
            print("calibration failed: \(result.failure?.text ?? "unknown"); keeping \(fmt(CrossOffOptions.defaultMinPeak)) (normal \(fmt(result.normalLevel)), big \(big)\(suggestion))")
            return
        }
        var profile = store.load(name) ?? UserProfile(name: name)
        profile.crossOffMinPeak = result.minPeak
        profile.updated = Date()
        try store.save(profile)
        print("big-breath level \(fmt(result.minPeak)) (normal \(fmt(result.normalLevel)), big \(big)); saved to profile \(name)")
    }

    /// A key that changes with each step, its prompt, and the seconds left in it.
    private static func describe(_ phase: BigBreathCalibrationSession.Phase,
                                 timing: BigBreathCalibrationSession.Timing) -> (String, String?, Double?) {
        switch phase {
        case .settling:
            ("settling", nil, nil)
        case .normal(let remaining):
            ("normal", "Breathe normally (\(Int(timing.normalSeconds)) s)", remaining)
        case .big(let index, let remaining):
            ("big \(index)", "Big breath \(index + 1) of \(timing.bigCount): in slow and deep, much bigger than normal", remaining)
        case .rest(let next, let remaining):
            ("rest \(next)", "Rest: breathe normally", remaining)
        case .done:
            ("done", nil, nil)
        }
    }

    private static func fmt(_ sigma: Double) -> String { String(format: "%.1fσ", sigma) }
}
