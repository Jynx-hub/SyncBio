import Foundation
import BreathCore
import BreathLink

/// `breathtalk accuracy`: prompts targets one at a time, scores what the engine reads, saves the result and the team
/// table, and prints the one number for the pitch. Also the simulator baseline across noise levels.
enum AccuracyCommand {
    static let defaultOut = "sessions/accuracy"

    @MainActor
    static func run(_ options: inout Options) async throws {
        let mode = options.positional.first ?? "live"
        if options.flag("game") { throw CLIError("accuracy measures Morse dots and dashes; the wave game has --challenge") }
        let out = URL(fileURLWithPath: options.string("out") ?? defaultOut)
        switch mode {
        case "live", "keys", "sim":
            try await session(mode, out: out, &options)
        case "baseline":
            try baseline(out: out, &options)
        case "summary":
            try options.checkAllUsed()
            let (url, skipped) = try AccuracyStore.writeSummary(in: out)
            for name in skipped { FileHandle.standardError.write(Data("breathtalk: skipped \(name) (unreadable)\n".utf8)) }
            print(try String(contentsOf: url, encoding: .utf8), terminator: "")
        default:
            throw CLIError("accuracy modes are live (default), keys, sim, baseline and summary")
        }
    }

    static func count(_ options: inout Options) throws -> Int {
        let count = try options.int("count") ?? 20
        guard (1...100).contains(count) else { throw CLIError("--count is 1–100 targets") }
        return count
    }

    static func seed(_ options: inout Options, default fallback: @autoclosure () -> Int) throws -> UInt64 {
        let value = try options.int("seed") ?? fallback()
        guard value >= 0 else { throw CLIError("--seed must be 0 or more") }
        return UInt64(value)
    }

    @MainActor
    static func session(_ mode: String, out: URL, _ options: inout Options) async throws {
        let count = try count(&options)
        let name = options.string("name")?.trimmingCharacters(in: .whitespaces)
        if mode != "sim", name?.isEmpty ?? true {
            throw CLIError("accuracy \(mode) needs --name (a first name or initials; it stays in local files)")
        }
        let timed = mode == "keys"
        var config = try BreathTalkCLI.engineConfig(&options, timed: timed)
        config.undo = nil  // accuracy scores every dash
        config.mode = .morse
        let profile = try ProfileRun(&options, saveByDefault: mode == "live", timed: timed)
        let profileLine = profile?.apply(to: &config, keepCutoff: options.string("cutoff") != nil)
        var sessionConfig = AccuracySession.Config()
        sessionConfig.waitForSettle = !timed

        let source: SignalSource
        let deckSeed: UInt64
        var live: LiveSource?
        var physiology: SyntheticPhysiology.Config?
        switch mode {
        case "sim":
            deckSeed = try seed(&options, default: 1)
            var body = SyntheticPhysiology.Config()
            body.noise = try options.double("noise") ?? 1
            body.missedBeatRate = try options.double("missed") ?? 0
            body.streams = try BreathTalkCLI.simulatedStreams(&options, signal: config.signal)
            BreathTalkCLI.fusionSim(&body, config: config, options: &options)
            body.hrSmoothingSeconds = try BreathTalkCLI.hrSmoothing(&options)
            physiology = body
            let deck = AccuracyDeck.make(count: count, seed: deckSeed)
            source = try ScriptedSource(script: AccuracyDeck.script(for: deck), physiology: body,
                                        timing: AccuracyBaseline.simulationTiming(session: sessionConfig), seed: deckSeed,
                                        engine: config, speed: try BreathTalkCLI.speed(&options))
        case "keys":
            guard Terminal.isInteractive else { throw CLIError("accuracy keys needs an interactive terminal") }
            deckSeed = try seed(&options, default: Int.random(in: 1...999_999))
            source = KeyboardSource(toggle: options.flag("toggle"))
        default:
            deckSeed = try seed(&options, default: Int.random(in: 1...999_999))
            let liveSource = try LiveCommands.liveSource(&options)
            live = liveSource
            source = liveSource
        }
        let mute = options.flag("mute")
        let plain = options.flag("plain") || !Terminal.isInteractive
        let volume = Float(try options.double("volume") ?? 1)
        try options.checkAllUsed()

        let deck = AccuracyDeck.make(count: count, seed: deckSeed)
        let engine = AccuracyBaseline.makeEngine(config)
        let session = AccuracySession(deck: deck, engine: engine, config: sessionConfig)
        let person = name ?? "simulated"
        let display: AccuracyDisplay = plain ? PlainAccuracyDisplay() : PanelAccuracyDisplay(
            timed: timed, quitHint: mode == "sim" ? "Ctrl-C quits" : "q quits (a stopped run is saved, marked stopped)")
        let speaker: Speaker = mute ? RecordingSpeaker() : AVSpeaker(volume: volume)
        if let live { LiveCommands.quitOnQ { live.stop() } }

        display.start(title: "\(person) · \(mode) · deck seed \(deckSeed)")
        if let profileLine { print(profileLine) }
        let runner = AccuracyRunner(session: session, display: display, speaker: speaker, buzz: live?.buzz)
        let recording = await runner.run(source, recording: { live?.recordingURL })
        live?.stop()
        await speaker.waitUntilDone()
        display.finish()
        // quitOnQ put the keyboard in raw mode, whichever display ran.
        Terminal.restore()
        if let failure = live?.failure { FileHandle.standardError.write(Data("breathtalk: \(failure)\n".utf8)) }

        let classifier = timed ? config.timedClassifier
            : engine.pipeline.activeSignal == .hr ? config.perSecondHRClassifier : config.heartRateClassifier
        let signal: String = switch config.signal {
        case _ where timed: "timed"
        case .auto: "auto"
        case .fixed(let s): s.rawValue
        }
        let report = AccuracyReport(person: person, date: Date(), source: AccuracyReport.Source(rawValue: mode) ?? .live,
                                    signal: signal, activeSignal: timed ? nil : engine.pipeline.activeSignal?.rawValue,
                                    classifier: .init(feature: classifier.feature.rawValue, cutoff: classifier.cutoff),
                                    decoderLetterGap: engine.decoder.config.letterGap, deckSeed: deckSeed, count: count,
                                    noise: physiology?.noise, missed: physiology?.missedBeatRate, recording: recording?.path,
                                    trials: session.trials)
        if !report.trials.isEmpty { print(headline(report)) }
        if let profile {
            profile.recordTrials(session.trials, sigma: engine.pipeline.detector.sigma)
            print(profile.finish(engine.pipeline))
        }
        if let recording { print("session recorded to \(recording.path) (breathtalk replay it)") }
        guard mode != "sim" else {
            print("(sim runs aren't saved; breathtalk accuracy baseline saves the simulator sweep)")
            return
        }
        guard !report.trials.isEmpty else {
            print("nothing scored, so nothing saved")
            return
        }
        let url = try AccuracyStore.save(report, in: out)
        let (summary, skipped) = try AccuracyStore.writeSummary(in: out)
        for name in skipped { FileHandle.standardError.write(Data("breathtalk: skipped \(name) (unreadable)\n".utf8)) }
        if let team = AccuracySummary.team(AccuracyStore.loadAll(in: out).reports) { print(AccuracySummary.teamLine(team)) }
        print("saved \(url.path)\(report.complete ? "" : " (stopped early: left out of the team number)")")
        print("summary \(summary.path)")
    }

    /// "Ryan: 85% (17/20) correct · …": the line to read out.
    static func headline(_ report: AccuracyReport) -> String {
        let s = report.summary
        var parts = [String(format: "%@: %.0f%% (%d/%d) correct", report.person as NSString, s.percent, s.correct, s.total)]
        if !report.complete { parts[0] += " (stopped at \(s.total)/\(report.count))" }
        parts.append(String(format: "symbols %.0f%%", s.symbolAccuracy))
        if let seconds = s.medianSecondsPerTarget { parts.append(String(format: "%.1f s per target", seconds)) }
        if let seconds = s.secondsPerBoardPick { parts.append(String(format: "%.1f s per board pick", seconds)) }
        if let seconds = s.estSecondsPerWord { parts.append(String(format: "≈ %.1f min per 5-letter word", seconds / 60)) }
        var line = parts.joined(separator: " · ")
        let confusions = s.topConfusions()
        if !confusions.isEmpty { line += "\n  mix-ups: " + confusions.joined(separator: ", ") }
        if s.dotAsDash + s.dashAsDot + s.missedBreaths + s.extraBreaths > 0 {
            line += "\n  breaths: \(s.dotAsDash) dot→dash, \(s.dashAsDot) dash→dot, \(s.missedBreaths) missed, \(s.extraBreaths) extra"
        }
        return line
    }

    static func baseline(out: URL, _ options: inout Options) throws {
        let seeds = try options.int("trials") ?? 10
        guard (1...100).contains(seeds) else { throw CLIError("--trials is 1–100 simulated people per cell") }
        let count = try count(&options)
        var config = try BreathTalkCLI.engineConfig(&options)
        config.mode = .morse
        var physiology = SyntheticPhysiology.Config()
        physiology.streams = try BreathTalkCLI.simulatedStreams(&options, signal: config.signal)
        BreathTalkCLI.fusionSim(&physiology, config: config, options: &options)
        physiology.hrSmoothingSeconds = try BreathTalkCLI.hrSmoothing(&options)
        try options.checkAllUsed()

        let streams = physiology.streams.map(\.rawValue).sorted().joined(separator: "+")
        print("Accuracy baseline: \(seeds) simulated people of \(count) targets per cell, streams \(streams)")
        let report = try AccuracyBaseline.run(seeds: seeds, count: count, physiology: physiology, engine: config)
        AccuracySummary.baselineTable(report).forEach { print($0) }
        if let typical = report.typical {
            print(String(format: "baseline at typical noise (%.1f, %.0f%% missed): %.0f%% correct", typical.noise, typical.missed * 100,
                         typical.summary.percent))
        }
        let url = try AccuracyStore.save(report, in: out)
        let (summary, _) = try AccuracyStore.writeSummary(in: out)
        print("saved \(url.path)\nsummary \(summary.path)")
    }
}

/// Feeds a source through an accuracy session: shows it, speaks each new target, and buzzes the band per scored target.
@MainActor
final class AccuracyRunner {
    let session: AccuracySession
    let display: AccuracyDisplay
    let speaker: Speaker
    let buzz: (() -> Void)?

    init(session: AccuracySession, display: AccuracyDisplay, speaker: Speaker, buzz: (() -> Void)?) {
        self.session = session
        self.display = display
        self.speaker = speaker
        self.buzz = buzz
    }

    /// Runs until every target is scored or the source ends (q). Returns the live recording, if there was one: read
    /// while the source runs, because stopping it clears the path.
    func run(_ source: SignalSource, recording: () -> URL?) async -> URL? {
        let reporter = source as? StatusReporting
        var recorded: URL?
        for await event in source.events() {
            for output in session.handle(event) {
                display.show(output, session: session)
                switch output {
                case .prompted(_, let target): speaker.speak(AccuracyText.spoken(target))
                case .scored: buzz?()
                default: break
                }
            }
            if let reporter {
                for notice in reporter.takeNotices() { display.note(notice, session: session) }
                display.status = reporter.statusLine
            }
            if recorded == nil { recorded = recording() }
            display.frame(session)
            if session.isFinished { break }
        }
        return recorded ?? recording()
    }
}
