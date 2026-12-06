import Foundation
import BreathCore
import BreathLink

/// `--profile NAME` on a run: starts the detector from the person's saved noise level and breath size, and once the
/// run's own warm-up proves clean, saves what it learned back (live by default; sim and replay with --save-profile).
final class ProfileRun {
    let name: String
    let store: JSONProfileStore
    let existing: UserProfile?
    let save: Bool
    /// Why a run that can't save doesn't, e.g. "replay reads profiles; add --save-profile to update".
    let readOnlyReason: String
    private(set) var applied: UserProfile.Applied?
    private(set) var learner = ProfileLearner(feature: .inhale)
    /// The source feeding the detector when its settle ended: what σ was measured on.
    private(set) var settledOn: HeartSignal?

    /// `--profile`, `--profile-dir`, `--save-profile`, `--no-save-profile`. Nil without `--profile`.
    init?(_ options: inout Options, saveByDefault: Bool, timed: Bool = false) throws {
        let saveFlag = options.flag("save-profile"), noSave = options.flag("no-save-profile")
        let dir = options.string("profile-dir")
        guard let raw = options.string("profile") else {
            if saveFlag || noSave || dir != nil { throw CLIError("--save-profile, --no-save-profile and --profile-dir go with --profile") }
            return nil
        }
        if timed { throw CLIError("--profile is for heart-rate input; spacebar breaths are timed directly") }
        if saveFlag, noSave { throw CLIError("use --save-profile or --no-save-profile, not both") }
        do { name = try JSONProfileStore.validName(raw) } catch { throw CLIError("\(error)") }
        store = JSONProfileStore(directory: dir.map { URL(fileURLWithPath: $0) } ?? JSONProfileStore.defaultDirectory())
        existing = store.load(name)
        save = saveByDefault ? !noSave : saveFlag
        readOnlyReason = saveByDefault ? "--no-save-profile" : "this run only reads it; add --save-profile to update"
    }

    /// Applies the profile to `config` and says what it set. `keepCutoff` when --cutoff was given, `keepMinPeak` when
    /// --min-peak was.
    func apply(to config: inout BreathTalkEngine.Config, keepCutoff: Bool, keepMinPeak: Bool = false) -> String {
        let kind = UserProfile.kind(for: config.signal)
        learner = ProfileLearner(feature: kind == .hr ? config.perSecondHRClassifier.feature : config.heartRateClassifier.feature)
        guard let existing else { return "profile \(name): new, so the usual \(Int(config.detector.settleSeconds)) s settle" }
        // Before the entry guard: a profile made only by calibration has no σ entry.
        let bigBreath = existing.applyCrossOffMinPeak(to: &config, explicit: keepMinPeak)
            .map { String(format: ", big breath ≥ %.1fσ (calibrated)", $0) } ?? ""
        guard let applied = existing.apply(to: &config, keepCutoff: keepCutoff) else {
            return "profile \(name): nothing saved for \(kind.rawValue) yet, so the usual \(Int(config.detector.settleSeconds)) s settle"
                + bigBreath
        }
        self.applied = applied
        var parts = [String(format: "profile %@: σ %.1f bpm", name as NSString, applied.sigma)]
        if let peak = applied.breathPeakBpm { parts[0] += String(format: ", breath %.1f bpm", peak) }
        parts[0] += " (\(applied.kind.rawValue), \(applied.runs) run\(applied.runs == 1 ? "" : "s"))"
        var then = "breaths count after \(Int(config.detector.settleSkipSeconds)) s"
        if let cap = applied.thresholdCap { then += String(format: ", threshold ≤ %.1f bpm", cap) }
        if let cutoff = applied.cutoff { then += String(format: ", dot/dash cutoff %.2f s", cutoff) }
        return parts[0] + " → " + then + bigBreath
    }

    /// Notes the source σ is being measured on, until the settle ends.
    func observe(_ pipeline: BreathPipeline) {
        if pipeline.detector.measuredSigma == nil || settledOn == nil { settledOn = pipeline.activeSignal }
    }

    func record(_ symbol: Symbol, _ breath: BreathEvent, sigma: Double?) {
        learner.record(symbol, breath, sigma: sigma)
    }

    func recordTrials(_ trials: [AccuracyTrial], sigma: Double?) {
        learner.recordTrials(trials, sigma: sigma)
    }

    /// The refinement line, once a run started from a prior has measured its own σ.
    static func refinement(_ detector: BreathEventDetector) -> String? {
        guard detector.config.prior != nil, let measured = detector.measuredSigma, let sigma = detector.sigma,
              let high = detector.thresholdHigh else { return nil }
        // Not "noise level set": the replay metric reads the last line with those words.
        return String(format: "noise level refined: measured σ %.1f bpm, using σ %.1f bpm, breath threshold %.1f bpm",
                      measured, sigma, high)
    }

    /// Saves what the run learned if its warm-up was clean, and says what happened.
    func finish(_ pipeline: BreathPipeline) -> String {
        let outcome = learner.outcome(existing: existing, name: name, measuredSigma: pipeline.detector.measuredSigma,
                                      coverage: pipeline.detector.settleCoverage,
                                      kind: (settledOn ?? pipeline.activeSignal).map(ProfileKind.init))
        switch outcome {
        case .skipped(let reason):
            return "profile \(name) not saved: \(reason)"
        case .saved(let profile, let kind, let entry, let previous):
            guard save else { return "profile \(name) not saved: \(readOnlyReason)" }
            do {
                try store.save(profile)
            } catch {
                return "profile \(name) not saved: \(error.localizedDescription)"
            }
            return "profile \(name) saved (\(kind.rawValue)): " + ProfileCommand.describe(entry) + ", \(previous) → \(entry.runs) runs"
        }
    }
}

/// Passes everything to the display it wraps, and feeds each breath to the profile; says when σ is refined.
final class ProfileTap: Display {
    private let inner: Display
    private let run: ProfileRun
    private let engine: BreathTalkEngine
    private let startLine: String
    private var refined = false

    init(_ inner: Display, run: ProfileRun, engine: BreathTalkEngine, startLine: String) {
        self.inner = inner
        self.run = run
        self.engine = engine
        self.startLine = startLine
    }

    var status: String? {
        get { inner.status }
        set { inner.status = newValue }
    }

    func start(label: String) {
        inner.start(label: label)
        // A note, so the panel shows it too.
        inner.note(startLine, engine: engine)
    }

    func show(_ output: EngineOutput, engine: BreathTalkEngine) {
        if case .symbol(let symbol, let breath) = output { run.record(symbol, breath, sigma: engine.pipeline.detector.sigma) }
        inner.show(output, engine: engine)
    }

    func note(_ text: String, engine: BreathTalkEngine) { inner.note(text, engine: engine) }

    func frame(_ engine: BreathTalkEngine) {
        run.observe(engine.pipeline)
        if !refined, let line = ProfileRun.refinement(engine.pipeline.detector) {
            refined = true
            inner.note(line, engine: engine)
        }
        inner.frame(engine)
    }

    func finish(spoken: [String]) { inner.finish(spoken: spoken) }
}

/// `breathtalk profile list|show|reset|learn`.
enum ProfileCommand {
    static func store(_ options: inout Options) -> JSONProfileStore {
        JSONProfileStore(directory: options.string("profile-dir").map { URL(fileURLWithPath: $0) } ?? JSONProfileStore.defaultDirectory())
    }

    static func describe(_ entry: UserProfile.Entry) -> String {
        var text = String(format: "σ %.1f bpm", entry.sigmaBpm)
        if let peak = entry.breathPeakBpm { text += String(format: ", breath %.1f bpm", peak) }
        return text
    }

    @MainActor
    static func run(_ options: inout Options) async throws {
        let action = options.positional.first ?? "list"
        let rest = Array(options.positional.dropFirst())
        switch action {
        case "list":
            let store = store(&options)
            try options.checkAllUsed()
            let names = store.list()
            if names.isEmpty { print("no profiles in \(store.directory.path)") }
            for name in names {
                guard let profile = store.load(name) else {
                    print("  \(name)  (unreadable)")
                    continue
                }
                let entries = ProfileKind.allCases.compactMap { kind in
                    profile.entries[kind].map { "\(kind.rawValue) \(describe($0)), \($0.runs) run\($0.runs == 1 ? "" : "s")" }
                }
                let calibrated = profile.crossOffMinPeak.map { [calibrationLine($0)] } ?? []
                print("  \(name)  " + (entries.isEmpty && calibrated.isEmpty ? "empty" : (entries + calibrated).joined(separator: " · ")))
            }
        case "show":
            guard let name = rest.first else { throw CLIError("profile show needs a name") }
            let store = store(&options)
            try options.checkAllUsed()
            guard let profile = store.load(try validName(name)) else { throw CLIError("no profile \"\(name)\" in \(store.directory.path)") }
            print(show(profile))
            print("file \(try store.url(for: name).path)")
        case "reset":
            guard let name = rest.first else { throw CLIError("profile reset needs a name") }
            let store = store(&options)
            try options.checkAllUsed()
            let deleted = try store.delete(try validName(name))
            print(deleted ? "profile \(name.lowercased()) reset (deleted)" : "no profile \"\(name)\" to reset")
        case "learn":
            guard rest.count == 2 else { throw CLIError("profile learn needs a name and a recorded session: profile learn NAME FILE.ndjson") }
            try await learn(name: try validName(rest[0]), path: rest[1], &options)
        default:
            throw CLIError("profile actions are list (default), show NAME, reset NAME and learn NAME FILE")
        }
    }

    static func validName(_ name: String) throws -> String {
        do { return try JSONProfileStore.validName(name) } catch { throw CLIError("\(error)") }
    }

    static func show(_ profile: UserProfile) -> String {
        var lines = ["profile \(profile.name), updated \(ISO8601DateFormatter().string(from: profile.updated))"]
        for kind in ProfileKind.allCases {
            guard let e = profile.entries[kind] else { continue }
            var line = "  \(kind.rawValue): \(describe(e)), \(e.runs) run\(e.runs == 1 ? "" : "s"), "
                + String(format: "warm-up coverage %.0f%%", e.settleCoverage * 100)
            if let cap = e.breathPeakBpm.map(ProfileCaps.thresholdCap(breathPeakBpm:)) {
                line += String(format: "\n    threshold capped at %.1f bpm", cap)
            }
            if e.dotMeasure != nil || e.dashMeasure != nil {
                let dot = e.dotMeasure.map { String(format: "%.1f s", $0) } ?? "–"
                let dash = e.dashMeasure.map { String(format: "%.1f s", $0) } ?? "–"
                line += "\n    dots \(dot), dashes \(dash) (\(e.feature ?? "?")"
                line += e.labeledDots + e.labeledDashes > 0 ? ", \(e.labeledDots)+\(e.labeledDashes) labelled)" : ", unlabelled)"
            }
            if let width = e.widthMedian { line += String(format: "\n    median width %.1f s", width) }
            lines.append(line)
        }
        if let minPeak = profile.crossOffMinPeak { lines.append("  " + calibrationLine(minPeak)) }
        return lines.joined(separator: "\n")
    }

    static func calibrationLine(_ minPeak: Double) -> String {
        String(format: "cross-off big breath ≥ %.1fσ (calibrated)", minPeak)
    }

    /// Replays a recording silently through a default Morse engine (no prior) and saves the profile from its warm-up.
    @MainActor
    static func learn(name: String, path: String, _ options: inout Options) async throws {
        let store = store(&options)
        var config = try BreathTalkCLI.engineConfig(&options)
        config.mode = .morse
        try options.checkAllUsed()
        let url = URL(fileURLWithPath: path)
        let text = try String(contentsOf: url, encoding: .utf8)
        let source: SignalSource = url.pathExtension == "ndjson"
            ? SessionReplaySource(name: url.lastPathComponent, records: try SessionLog.read(text), speed: nil)
            : ReplaySource(name: url.lastPathComponent, samples: try RawExportParser.parse(text, intervalColumn: nil), speed: nil)
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        var learner = ProfileLearner(feature: config.heartRateClassifier.feature)
        var settledOn: HeartSignal?
        for await event in source.events() {
            for case .symbol(let symbol, let breath) in engine.handle(event) {
                learner.record(symbol, breath, sigma: engine.pipeline.detector.sigma)
            }
            if engine.pipeline.detector.measuredSigma == nil || settledOn == nil { settledOn = engine.pipeline.activeSignal }
        }
        let detector = engine.pipeline.detector
        let outcome = learner.outcome(existing: store.load(name), name: name, measuredSigma: detector.measuredSigma,
                                      coverage: detector.settleCoverage,
                                      kind: (settledOn ?? engine.pipeline.activeSignal).map(ProfileKind.init))
        switch outcome {
        case .skipped(let reason):
            print("profile \(name) not saved: \(reason)")
        case .saved(let profile, let kind, let entry, let previous):
            try store.save(profile)
            print("profile \(name) saved (\(kind.rawValue)): \(describe(entry)), \(previous) → \(entry.runs) runs, "
                  + "from \(learner.peaks.count) breaths")
        }
    }
}
