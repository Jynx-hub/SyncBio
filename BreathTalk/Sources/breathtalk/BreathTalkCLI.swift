import Foundation
import BreathCore
import BreathLink
import BreathView

let usage = """
BreathTalk: breathe Morse, or play the wave game, and hear your words.

USAGE
  breathtalk sim "<script>"   Generated heartbeat data for a script, through the real breath detector
  breathtalk keys             Hold the spacebar to inhale (1–2 s dot, 5–6 s dash)
  breathtalk replay <file>    Replay a raw sensor CSV (beat-to-beat intervals), or a recorded live session (.ndjson)
  breathtalk live             The live band, through the Bridge app on an iPhone (same Wi-Fi as this Mac)
  breathtalk demo [<file>]    A recorded live session, played exactly like live (real time, speech): the fallback
                              when the band won't cooperate. Default file sessions/demo.ndjson
  breathtalk fake-bridge ["<script>"]  Stand in for the iPhone: stream generated beats and heart rate to breathtalk live
  breathtalk inspect <file>   A recorded live session's streams: counts, gaps, coverage, battery, band and phone events
  breathtalk token            Check the SDK key by minting one sign-in token (not shown, never used)
  breathtalk sweep ["<script>"]  Decode rate across noise and missed beats, plus dot/dash separation
  breathtalk board            Phrase shortcuts, commands, the Morse table and the wave game
  breathtalk accuracy         Accuracy test: 20 prompted dots, dashes and short letters, scored and saved
  breathtalk pace             Breathe to cues on the live band for ~4 min, then score which band signal follows
                              the breath (live's link options; --speak says the cues)
  breathtalk pace-report <file>  Score a recorded pace run again (--csv FILE writes every signal, for plotting)
  breathtalk profile [list|show N|reset N|learn N <file>]  Saved per-person profiles (see PROFILES)
  breathtalk calibrate --profile N [<file>]  Find N's big-breath level for cross-off (--min-peak); live, or a recording
  breathtalk word-cost         Breaths and picks per word on sample sentences, ranking before vs after context
                              (--passes N, default 2; local only)

ACCURACY (accuracy [live|keys|sim|baseline|summary])
  live (default) --name N  The band through the Bridge app; 5–6 minutes (--count 16 for under 5)
  keys --name N            The same flow on the spacebar (a dry run, no band)
  sim                      One simulated person through the same panel (not saved)
  baseline                 Simulated people across noise 0–3 and 0%/2% missed beats (--trials per cell)
  summary                  Rebuild and print the team table
  --name N         First name or initials; results stay in local files
  --count N        Targets (default 20)    --seed N  Deck seed (printed; random for live and keys)
  --out DIR        Where results go (default sessions/accuracy, which git ignores)

WAVE GAME (--game with sim, keys, replay, live, fake-bridge)
  Each round shows 4 words, each on its own wave line of 2 breaths: short (1–2 s deep inhale) is a narrow hill,
  long (5–6 s slow inhale) a wide one. Every breath moves the ball along the lines that still match; the last line
  left is the word, spoken right away. Stay still and new words come; the next round follows what you said.
  --game           Play the wave game instead of Morse
  --choices N      4 words a round (2 breaths each, default) or 8 (3 breaths each)
  --challenge      One word per round is the target; keeps score (never saves the vocabulary)
  --select M       How a word is picked: code (default) breathes its line; scan lights the words one at a time
                   and one breath of any length picks the lit one (detection only, no short/long)
  --dwell S        scan: seconds each word stays lit (default 5 on beats, 6 on --signal hr, 2.5 on keys)
                   crossoff: a steady beat; each beat, breathe (B) or hold (H). Options whose code doesn't match are
                   crossed off until one is left (4 options = 2 beats, 8 = 3). Doing nothing (all H) picks the last
                   option once, then the game waits for a start again
  --beat S         crossoff: seconds per beat (default 6 on beats, 7 on --signal hr, 3 on keys)
  --min-peak SIGMA crossoff: only breaths peaking at this many σ or more count (default \(CrossOffOptions.defaultMinPeak) on the band; 0 = every
                   breath). Smaller ones are ignored, so normal breathing reads as a hold; a big one starts the game
                   With --profile, a level saved by `breathtalk calibrate` is used unless --min-peak is given
  --inhale-exhale  crossoff, EXPERIMENTAL: beats read inhale (I) or exhale (E), guessed from heart rate; a beat with
                   neither repeats
  Enter            One deep breath starts the game; Enter (Return) does the same without one, like the phone's Go
                   (live, keys, demo; prints "started (Go)")
  In sim scripts, [..] [-.] breathes short·short, then long·short; {PICK 3} picks the third word either way
  (scan: waits for it to light, then one breath; crossoff: a breath in each B beat, normal breathing in each H
  beat); {BREATHE} is one short breath now.

LIVE SCREEN (--web with sim, keys, replay, live, demo)
  A big page for a projector on http://localhost:7470 (this Mac only): the wave, each breath marked dot or dash,
  the Morse symbols, the word and sentence, suggestions, signal quality and the phone and band. f goes full screen.
  In the wave game it shows a Go button (or press Enter on the page) until the game starts.
  --web            Serve the live screen while the run plays
  --web-port N     Its port (default 7470; if that's taken, any free port, and the URL is printed)
  --no-wait        sim, keys, replay: start right away instead of waiting for the page to open, and quit when the
                   run ends instead of keeping the final screen up until q

PROFILES (--profile with live, sim, replay, demo, accuracy; --game too)
  A profile keeps a person's resting noise level, breath size and dot/dash timing from an earlier clean warm-up, so
  breaths count after 10 s instead of 30, and a fidget in the warm-up can't push the threshold above their breaths
  (σ at most 3 bpm and within 0.5–1.5× the saved one; threshold at most 8 bpm). Saved only after a clean warm-up
  (σ ≤ 3 bpm, ≥ 50% of samples), blended half and half with what was saved.
  --profile NAME       Start from NAME's profile (a-z, 0-9, _ and -; a new name starts as usual and is created)
  --save-profile       sim, replay, demo, accuracy sim: update the profile too (live and accuracy live do by default)
  --no-save-profile    live, accuracy live: read the profile but don't update it
  --profile-dir DIR    Where profiles live (default ~/Library/Application Support/BreathTalk/profiles)
  profile learn N FILE Build or update N from a recording's warm-up (replayed silently, no prior)
  calibrate --profile N [FILE]  Settle, 20 s of normal breathing, then 3 big breaths; saves N's cross-off
                       big-breath level (3–10σ) or keeps 5σ and says why. Live by default, or replays a recorded
                       session; uses the phone's band detection (PPG, 4 bpm cap, weak coverage 0.3) unless --signal,
                       --threshold-cap or --weak-coverage say otherwise

SCRIPTS (sim, sweep)
  Letters spell, a space is a word gap, {ACCEPT} {NEXT} {SPEAK} {UNDO} {SOS} send those codes,
  {PAUSE 12} breathes normally for 12 s, [.-..] sends a raw code; --game also takes {PICK n} and {BREATHE}.
  Examples: "HI"   "W"   "WA{ACCEPT}"   "I NEED{SPEAK}"

SIGNAL CHECKS (on by default; README › Signal checks)
  --threshold-cap BPM  Cap on the breath threshold (default 6; 0 = no cap)
  --no-start-gate      Don't wait for steady beats before the warm-up
  --no-settle-gap      Don't leave grid gaps out of the warm-up's noise measure
  --no-noisy-restart   Keep a warm-up's noise level even over 4.5 bpm
  --no-hold            Count breaths even while the signal is weak
  --weak-coverage F    Beat coverage over 20 s under which the signal is weak (default 0.4)
  --steady-coverage F  Beat coverage over 10 s that counts as steady (default 0.7)
  --no-undo            A 9 s hold (spacebar, hold button) is a dash, not an undo

OPTIONS
  --speed N        Playback speed for sim/replay (default 1; 0 = as fast as possible)
  --fast           Same as --speed 4
  --speak          Say words out loud (off for now, except in demo: words print as SPEAK lines)
  --mute           Don't speak (the default for now; demo speaks unless --mute)
  --plain          One line per event instead of the live panel
  --volume V       Speech volume 0–1 (default 1)
  --noise X        sim: beat noise, 0 clean · 1 typical · 2+ hard (default 1)
  --missed P       sim: chance of a missed beat (default 0)
  --seed N         sim: random seed (default 1)
  --trials N       sweep: seeds per cell (default 10)
  --feature F      Dot/dash measure for detected breaths: inhale, climb, rise or width
  --cutoff S       Dot/dash cutoff in seconds (detected breaths; with keys, the hold length)
  --signal S       Heart-rate source for detection: auto (default; beats, else the band's heart rate, else
                   PPG beats), bbi, hr or ppg. sim and sweep simulate that stream. fused (experimental): auto's
                   source plus PPG pulse size, baseline and beat rate, weighted by how well each follows the
                   breath; sim adds PPG with breathing on it. BREATHTALK_SIGNAL=S stands in when --signal isn't given
  --hr-smoothing S sim, sweep: seconds the simulated band averages its heart rate over (default 2)
  --column NAME    replay: the beat-interval column, if it isn't named *bbi* or *ibi*
  --toggle         keys: tap space to start an inhale and tap again to end it
  --hybrid         keys only: c arms a fresh BreathCode menu, m returns to Morse
                   Cannot combine with --game or --web; use --speak for audible output
  --vocab PATH     Vocabulary file (default ~/Library/Application Support/BreathTalk/vocabulary.json)
  --save           sim/replay: save what's learned to the vocabulary file (keys saves by default)
  --no-save        keys, live: don't save what's learned

LIVE (live, fake-bridge, token)
  --port N         Link port (default 7468)
  --local          live: accept only this Mac (for fake-bridge here); no Bonjour
  --record-dir D   live: where session recordings go (default ./sessions)
  --no-record      live: don't record the session
  --no-replies     live: don't relay reply menus from the reply server (breathcode) to the phone's Word Waves
  --env PATH       live, token: the .env file holding SENSORBIO_SDK_KEY (default ./.env)
  --code NNNNNN    live, fake-bridge: the link code (default: the one saved for this Mac, shown by live)
  --host H         fake-bridge: connect to this address instead of finding the Mac over Bonjour
  --replay FILE    fake-bridge: stream a raw sensor CSV instead of a script
  --gap S          inspect: shortest gap reported, in seconds (default 1)
  --streams LIST   fake-bridge, sim, sweep: which band streams to send, from bbi,hr,snr,ppg (fake-bridge
                   default bbi,hr,snr; sim and sweep follow --signal); hr and ppg are made from the beats

DEMO (demo; see docs/project/demo-runbook.md)
  Opens on live's waiting screen; space starts the recording, which then stays on its last screen until q.
  Speaks out loud by default, unlike the other commands; --mute silences it.
  --check          Dry run, muted and fast: when it settles, what it says and when, and a --from to use
  --from S         Start S seconds in; what comes before runs at once, silently, so the detector is settled
  --script "<s>"   No recording: a simulated band breathing the script (--noise, --missed, --seed as in sim)
  --no-tag         Hide the dim "demo" tag in the panel's title line
  --web            The live screen too, shown as live shows it (space still starts; no wait for the page)
  --code, --port, --env, --local: shown on the waiting screen as live would show them
"""

@main
struct BreathTalkCLI {
    @MainActor
    static func main() async {
        // Line-buffered, so `--plain` output reaches a log or a pipe as it happens (live runs for a long time).
        setvbuf(stdout, nil, _IOLBF, 0)
        var args = Array(CommandLine.arguments.dropFirst())
        // `breathtalk help`, or `--help` / `-h` anywhere (`breathtalk demo --help`): the usage.
        guard let command = args.first, command != "help", !args.contains("--help"), !args.contains("-h") else {
            print(usage)
            return
        }
        args.removeFirst()
        do {
            var options = try Options(args)
            try await run(command, &options)
        } catch {
            Terminal.restore()
            FileHandle.standardError.write(Data("breathtalk: \(error)\n".utf8))
            exit(2)
        }
    }

    @MainActor
    static func run(_ command: String, _ options: inout Options) async throws {
        switch command {
        case "sim":
            guard let script = options.positional.first else { throw CLIError("sim needs a script, like: breathtalk sim \"HI\"") }
            var physiology = SyntheticPhysiology.Config()
            physiology.noise = try options.double("noise") ?? 1
            physiology.missedBeatRate = try options.double("missed") ?? 0
            let seedValue = try options.int("seed") ?? 1
            guard seedValue >= 0 else { throw CLIError("--seed must be 0 or more") }
            let seed = UInt64(seedValue)
            let config = try engineConfig(&options)
            physiology.streams = try simulatedStreams(&options, signal: config.signal)
            fusionSim(&physiology, config: config, options: &options)
            physiology.hrSmoothingSeconds = try hrSmoothing(&options)
            let source = try ScriptedSource(script: script, physiology: physiology, seed: seed, engine: config, speed: try speed(&options))
            let engine = try await play(source, config: config, options: &options, saveByDefault: false)
            if let fusion = engine.pipeline.fusion { print(fusion.summary) }
        case "keys":
            let controls = options.flag("hybrid") ? HybridControlMailbox() : nil
            let go = GoMailbox()
            let source = KeyboardSource(toggle: options.flag("toggle"), hybrid: controls, go: go)
            guard Terminal.isInteractive else { throw CLIError("keys needs an interactive terminal") }
            let config = try engineConfig(&options, timed: true)
            let hybrid = controls.map { HybridController(controls: $0, clock: { source.currentTime }) }
            try await play(source, config: config, options: &options, saveByDefault: true, hybrid: hybrid, go: go)
        case "replay":
            guard let path = options.positional.first else { throw CLIError("replay needs a CSV file or a recorded session") }
            let url = URL(fileURLWithPath: path)
            let text = try String(contentsOf: url, encoding: .utf8)
            let source: SignalSource
            if url.pathExtension == "ndjson" {
                source = SessionReplaySource(name: url.lastPathComponent, records: try SessionLog.read(text), speed: try speed(&options))
            } else {
                let samples = try RawExportParser.parse(text, intervalColumn: options.string("column"))
                source = ReplaySource(name: url.lastPathComponent, samples: samples, speed: try speed(&options))
            }
            let config = try engineConfig(&options)
            if url.pathExtension != "ndjson", config.signal != .auto, config.signal != .fixed(.bbi) {
                throw CLIError("a CSV export has beats only; --signal hr and ppg need a recorded session (.ndjson)")
            }
            let engine = try await play(source, config: config, options: &options, saveByDefault: false)
            let ppg = engine.pipeline.ppgBeats
            if ppg.segments > 0 {
                let coverage = ppg.spanSeconds > 0 ? 100 * ppg.coveredSeconds / ppg.spanSeconds : 0
                print(String(format: "PPG: %d beats found in %d unbroken stretches, %.0f of %.0f s covered (%.0f%%), %@ pulses",
                             ppg.beatCount, ppg.segments, ppg.coveredSeconds, ppg.spanSeconds, coverage,
                             (ppg.polarity?.rawValue ?? "undecided") as NSString))
            }
            if let fusion = engine.pipeline.fusion { print(fusion.summary) }
        case "live":
            let source = try LiveCommands.liveSource(&options)
            let config = try engineConfig(&options)
            let relay = options.flag("no-replies") ? nil : LiveCommands.replyRelay(for: source)
            let go = GoMailbox()
            LiveCommands.quitOnQ(go: go) { source.stop() }
            try await play(source, config: config, options: &options, saveByDefault: true,
                           buzz: source.buzz, cueStart: source.cueStart,
                           publish: { source.show(ScreenState(engine: $0, lastSpoken: $1),
                                                  board: BoardPhrase.board(for: $0.composer.vocabulary)) }, go: go)
            await relay?.stop()
            Terminal.restore()
            if let url = source.recordingURL { print("session recorded to \(url.path) (breathtalk replay it)") }
            if let failure = source.failure { throw CLIError(failure) }
        case "demo":
            try await DemoCommands.run(&options)
        case "fake-bridge":
            let target: BridgeClient.Target
            if let host = options.string("host") {
                target = .host(host, port: try LiveCommands.port(&options))
            } else if options.string("port") != nil {
                throw CLIError("--port goes with --host; over Bonjour the port is found automatically")
            } else {
                target = .discover
            }
            let code = try LiveCommands.linkCode(&options)
            // The simulated user waits for what the Mac will show: letters in Morse, picks in the wave game.
            var engine = BreathTalkEngine.Config()
            try applyGame(&options, to: &engine)
            var samples: [SensorSample]
            let label: String
            if let path = options.string("replay") {
                let url = URL(fileURLWithPath: path)
                samples = try RawExportParser.parse(try String(contentsOf: url, encoding: .utf8), intervalColumn: options.string("column"))
                label = url.lastPathComponent
            } else {
                let script = options.positional.first ?? "HI"
                var physiology = SyntheticPhysiology.Config()
                physiology.noise = try options.double("noise") ?? 1
                physiology.missedBeatRate = try options.double("missed") ?? 0
                let seedValue = try options.int("seed") ?? 1
                guard seedValue >= 0 else { throw CLIError("--seed must be 0 or more") }
                let simulation = try BreathSimulation.run(script: script, physiology: physiology, seed: UInt64(seedValue), engine: engine)
                samples = simulation.events.compactMap { if case .sample(let s) = $0 { s } else { nil } }
                label = "\"\(script)\""
            }
            let streams = try streamSet(&options, default: ["bbi", "hr", "snr"])
            samples = Self.streams(samples, keep: streams)
            if options.string("speed") != nil || options.flag("fast") {
                throw CLIError("fake-bridge streams in real time, like the band; live maps beats onto its own clock")
            }
            try options.checkAllUsed()
            try await FakeBridge.run(target: target, code: code, samples: samples, label: label)
        case "inspect":
            guard let path = options.positional.first else { throw CLIError("inspect needs a recorded session (.ndjson)") }
            let gap = try options.double("gap") ?? 1
            guard gap.isFinite, gap > 0 else { throw CLIError("--gap must be more than 0 seconds") }
            try options.checkAllUsed()
            try Inspect.run(path: path, gap: gap)
        case "token":
            try await LiveCommands.checkToken(&options)
        case "sweep":
            if options.flag("game") { throw CLIError("sweep measures Morse decoding; for the wave game, run sim --game") }
            let script = options.positional.first ?? "HELLO"
            let trials = try options.int("trials") ?? 10
            let config = try engineConfig(&options)
            var physiology = SyntheticPhysiology.Config()
            physiology.streams = try simulatedStreams(&options, signal: config.signal)
            fusionSim(&physiology, config: config, options: &options)
            physiology.hrSmoothingSeconds = try hrSmoothing(&options)
            try options.checkAllUsed()
            try Sweep.run(script: script, trials: max(1, trials), config: config, physiology: physiology)
        case "board":
            try options.checkAllUsed()
            printBoard()
        case "accuracy":
            try await AccuracyCommand.run(&options)
        case "pace":
            try await PaceCommand.live(&options)
        case "profile":
            try await ProfileCommand.run(&options)
        case "calibrate":
            try await CalibrateCommand.run(&options)
        case "pace-report":
            guard let path = options.positional.first else { throw CLIError("pace-report needs a recorded pace run (.ndjson)") }
            let csv = options.string("csv")
            try options.checkAllUsed()
            try PaceCommand.report(path: path, csv: csv)
        case "word-cost":
            try WordCostCommand.run(&options)
        default:
            throw CLIError("unknown command \"\(command)\"; run breathtalk help")
        }
    }

    @MainActor @discardableResult
    static func play(_ source: SignalSource, config: BreathTalkEngine.Config, options: inout Options,
                     saveByDefault: Bool, buzz: (() -> Void)? = nil, cueStart: (() -> Void)? = nil,
                     publish: ((BreathTalkEngine, String?) -> Void)? = nil,
                     tag: String? = nil, speakByDefault: Bool = false,
                     hybrid: HybridController? = nil, go: GoMailbox? = nil) async throws -> BreathTalkEngine {
        var config = config
        let profile = try ProfileRun(&options, saveByDefault: saveByDefault, timed: source is KeyboardSource)
        let profileLine = profile?.apply(to: &config, keepCutoff: options.string("cutoff") != nil,
                                          keepMinPeak: options.string("min-peak") != nil)
        if hybrid != nil && config.mode != .morse {
            throw CLIError("--hybrid and --game are separate modes; run either one")
        }
        // Silent by default for now (2026-12-05, Steven): words print as SPEAK lines. --speak says them out loud.
        // `demo` speaks by default: it stands in for the live demo in front of the room.
        let speak = options.flag("speak")
        let mute = options.flag("mute") || !(speak || speakByDefault)
        let plain = options.flag("plain") || !Terminal.isInteractive || hybrid != nil
        let volume = Float(try options.double("volume") ?? 1)
        // Challenge picks are practice at random targets, never what the user means to say.
        let save = (saveByDefault ? !options.flag("no-save") : options.flag("save")) && !config.game.challenge
        let vocabURL = options.string("vocab").map { URL(fileURLWithPath: $0) } ?? JSONVocabularyStore.defaultURL()
        let web = try webOptions(&options, source: source)
        if hybrid != nil && web != nil {
            throw CLIError("--hybrid uses the terminal reply menu; contextual web display is not implemented")
        }
        try options.checkAllUsed()

        let fileStore = JSONVocabularyStore(url: vocabURL)
        let store: VocabularyStore = save ? fileStore : InMemoryVocabularyStore(fileStore.load())
        let engine = BreathTalkEngine(config: config, composer: Composer(store: store))
        let speaker: Speaker = mute ? RecordingSpeaker() : AVSpeaker(volume: volume)
        var display: Display
        if plain {
            display = PlainDisplay()
        } else {
            let panel = PanelDisplay()
            panel.tag = tag
            display = panel
        }
        var server: WebServer?
        // The page's Go button presses the same Go as Enter (wave game only).
        let go = go ?? (web != nil && config.mode == .game ? GoMailbox() : nil)
        if let web {
            let started = WebServer(page: LivePage.html)
            if config.mode == .game, let go { started.onGo = { go.press() } }
            let port = try await started.start(port: web.port)
            let url = "http://localhost:\(port)"
            let link = source as? LinkStatusReporting
            let page = WebDisplay(model: LiveViewModel(label: source.label, source: web.kind, speed: web.speed),
                                  server: started, linkStatus: link.map { link in { link.linkStatus } })
            page.publishInitial(engine)
            print("live screen: \(url)" + (port != web.port ? " (port \(web.port) was taken)" : ""))
            if web.waitForPage {
                print("waiting for the page to open (or pass --no-wait)…")
                await started.waitForClient()
            }
            display = TeeDisplay(display, page, engine: engine, startNotes: ["live screen: \(url)"])
            server = started
        }
        if let profile, let profileLine { display = ProfileTap(display, run: profile, engine: engine, startLine: profileLine) }
        _ = await Runner(engine: engine, speaker: speaker, display: display, buzz: buzz, cueStart: cueStart,
                         publish: publish, hybrid: hybrid, go: go).run(source)
        if let error = engine.composer.saveError {
            FileHandle.standardError.write(Data("breathtalk: couldn't save the vocabulary: \(error)\n".utf8))
        }
        if let profile { print(profile.finish(engine.pipeline)) }
        if let server, let web {
            if web.holdAfter {
                print("the live screen stays up with the final state; press q or Ctrl-C to quit")
                await holdUntilQuit()
            }
            server.stop()
        }
        return engine
    }

    struct WebOptions {
        var port: UInt16
        var kind: LiveViewSource
        var speed: Double
        /// Start only once a page is open, so the projector shows the run from the start.
        var waitForPage: Bool
        /// Keep the final screen up after the run ends, until q.
        var holdAfter: Bool
    }

    /// `--web`, `--web-port N`, `--no-wait`: the live screen. Nil without `--web`.
    static func webOptions(_ options: inout Options, source: SignalSource) throws -> WebOptions? {
        let web = options.flag("web")
        let port = try options.int("web-port")
        let noWait = options.flag("no-wait")
        guard web else {
            if port != nil || noWait { throw CLIError("--web-port and --no-wait go with --web") }
            return nil
        }
        if let port, !(0...65535).contains(port) { throw CLIError("--web-port is 0 to 65535") }
        // A demo shows as live: it is played to look like the band, and it waits for space and holds its last screen
        // by itself, so the page adds no waits (and no second reader for q).
        let kind: LiveViewSource = source is LiveSource || source is DemoSource ? .live : source is KeyboardSource ? .keys
            : source is ScriptedSource ? .sim : .replay
        let finite = kind == .sim || kind == .replay
        var speed = 1.0
        if finite {
            // The page scrolls in real time; as-fast-as-possible would be over before it drew.
            guard let value = try Self.speed(&options) else { throw CLIError("--web plays in real time; use a --speed above 0") }
            speed = value
        }
        return WebOptions(port: UInt16(port ?? Int(WebServer.defaultPort)), kind: kind, speed: speed,
                          waitForPage: kind != .live && !noWait, holdAfter: finite && !noWait)
    }

    /// Waits for q (or Ctrl-C, when there's no keyboard to read).
    static func holdUntilQuit() async {
        guard Terminal.isInteractive, isatty(STDIN_FILENO) == 1 else {
            while true { try? await Task.sleep(for: .seconds(3600)) }
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            LiveCommands.quitOnQ { continuation.resume() }
        }
        Terminal.restore()
    }

    /// `--streams bbi,hr,snr`: which of the band's streams a stand-in sends.
    static func streamSet(_ options: inout Options, default fallback: Set<String>) throws -> Set<String> {
        guard let text = options.string("streams") else { return fallback }
        let names = Set(text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
        let known: Set<String> = ["bbi", "hr", "snr", "ppg"]
        guard !names.isEmpty, names.isSubset(of: known) else { throw CLIError("--streams is a list of bbi, hr, snr, ppg") }
        return names
    }

    /// Keeps the chosen streams, adding the band's once-a-second `hr` and raw PPG (made from the beats) if they're
    /// asked for and the samples don't carry them already.
    static func streams(_ samples: [SensorSample], keep: Set<String>) -> [SensorSample] {
        var emulator = BandHREmulator()
        var ppg = SyntheticPPG()
        let makePPG = keep.contains("ppg") && !samples.contains { if case .ppg = $0 { true } else { false } }
        var out: [SensorSample] = []
        for sample in samples {
            let hr = emulator.push(sample)
            if keep.contains("hr") { out += hr }
            let waveform = ppg.push(sample)
            if makePPG { out += waveform }
            let name = switch sample {
            case .bbi: "bbi"
            case .hr: "hr"
            case .snr: "snr"
            case .ppg: "ppg"
            }
            if keep.contains(name) { out.append(sample) }
        }
        return out
    }

    static func speed(_ options: inout Options) throws -> Double? {
        let fast = options.flag("fast")
        let speed = try options.double("speed")
        if fast, speed != nil { throw CLIError("use --fast or --speed, not both") }
        let value = fast ? 4 : speed ?? 1
        guard value.isFinite, value >= 0 else { throw CLIError("--speed must be 0 or more") }
        return value > 0 ? value : nil
    }

    /// `timed` is for the spacebar: `--cutoff` then sets the hold length that splits dots from dashes.
    static func engineConfig(_ options: inout Options, timed: Bool = false) throws -> BreathTalkEngine.Config {
        var config = timed ? BreathTalkEngine.Config.directInput : BreathTalkEngine.Config()
        try applyGame(&options, to: &config)
        try applySignal(&options, to: &config)
        let feature = try options.string("feature").map { name in
            guard let feature = SymbolClassifier.Feature(rawValue: name) else { throw CLIError("--feature is inhale, climb, rise or width") }
            guard !timed else { throw CLIError("--feature is for heart-rate input; spacebar breaths are timed directly") }
            return feature
        }
        let cutoff = try options.double("cutoff")
        if let cutoff, !(cutoff.isFinite && cutoff > 0) { throw CLIError("--cutoff must be more than 0 seconds") }
        let signal = options.string("signal")
        if timed {
            if signal != nil { throw CLIError("--signal is for heart-rate input; spacebar breaths are timed directly") }
        } else {
            (config.signal, config.fusion) = try RespiratoryFusion.Config.parse(signal: signal, environment: ProcessInfo.processInfo.environment)
        }
        if timed {
            if let cutoff { config.timedClassifier = SymbolClassifier(feature: .width, cutoff: cutoff) }
        } else if feature != nil || cutoff != nil {
            // --feature and --cutoff set the classifier for the source being tuned: per-second heart rate with
            // --signal hr, beats otherwise.
            if config.signal == .fixed(.hr) {
                let current = config.perSecondHRClassifier
                config.perSecondHRClassifier = SymbolClassifier(feature: feature ?? current.feature, cutoff: cutoff ?? current.cutoff)
            } else {
                let current = config.heartRateClassifier
                config.heartRateClassifier = SymbolClassifier(feature: feature ?? current.feature, cutoff: cutoff ?? current.cutoff)
            }
        }
        return config
    }

    /// `--game`, `--choices 4|8`, `--challenge`: the wave game instead of Morse.
    static func applyGame(_ options: inout Options, to config: inout BreathTalkEngine.Config) throws {
        if options.flag("game") { config.mode = .game }
        let choices = try options.int("choices")
        let challenge = options.flag("challenge")
        if config.mode != .game, choices != nil || challenge { throw CLIError("--choices and --challenge go with --game") }
        if let choices {
            guard choices == 4 || choices == 8 else { throw CLIError("--choices is 4 (2 breaths a word) or 8 (3 breaths)") }
            config.game.breathsPerWord = choices == 8 ? 3 : 2
        }
        if let name = options.string("select") {
            guard let select = SelectMode(rawValue: name) else { throw CLIError("--select is code, scan or crossoff") }
            if select != .code, config.mode != .game {
                throw CLIError("--select \(name) picks from the wave game's rounds (--game); Morse spelling keeps short and long breaths")
            }
            config.game.select = select
        }
        if let dwell = try options.double("dwell") {
            guard config.game.select == .scan else { throw CLIError("--dwell goes with --game --select scan") }
            guard dwell.isFinite, dwell >= 1 else { throw CLIError("--dwell is 1 second or more") }
            config.gameTiming.scanDwell = dwell
            config.perSecondHRGameTiming.scanDwell = dwell
        }
        if let beat = try options.double("beat") {
            guard config.game.select == .crossoff else { throw CLIError("--beat goes with --game --select crossoff") }
            guard beat.isFinite, beat >= 1 else { throw CLIError("--beat is 1 second or more") }
            config.gameTiming.beatSeconds = beat
            config.perSecondHRGameTiming.beatSeconds = beat
        }
        if let minPeak = try options.double("min-peak") {
            guard config.game.select == .crossoff else { throw CLIError("--min-peak goes with --game --select crossoff") }
            guard minPeak.isFinite, minPeak >= 0 else { throw CLIError("--min-peak is a peak size in σ, 0 or more (0 = every breath)") }
            config.crossOffMinPeak = minPeak == 0 ? nil : minPeak
        } else if config.game.select == .crossoff {
            config.crossOffMinPeak = CrossOffOptions.defaultMinPeak
        }
        if options.flag("inhale-exhale") {
            guard config.game.select == .crossoff else { throw CLIError("--inhale-exhale goes with --game --select crossoff") }
            config.game.inhaleExhale = true
        }
        if challenge {
            config.game.challenge = true
            // sim repeats with its --seed; everywhere else the targets change from run to run.
            let seed = try options.int("seed") ?? Int(Date().timeIntervalSince1970)
            config.game.seed = UInt64(max(0, seed))
        }
    }

    /// What a simulated band streams: `--streams` if given, else whatever `--signal` uses (beats for auto).
    static func simulatedStreams(_ options: inout Options, signal: SignalMode) throws -> Set<HeartSignal> {
        if options.string("streams") != nil {
            return Set(try streamSet(&options, default: []).compactMap(HeartSignal.init(rawValue:)))
        }
        switch signal {
        case .auto, .fixed(.bbi): return [.bbi]
        case .fixed(let other): return [other]
        }
    }

    /// With the fused signal a simulated band streams PPG too (unless `--streams` says otherwise), with breathing's
    /// marks on it.
    static func fusionSim(_ physiology: inout SyntheticPhysiology.Config, config: BreathTalkEngine.Config, options: inout Options) {
        guard config.fusion != nil else { return }
        let streams = physiology.streams
        physiology.addBreathingPPG()
        if options.string("streams") != nil { physiology.streams = streams }
    }

    static func hrSmoothing(_ options: inout Options) throws -> Double {
        let value = try options.double("hr-smoothing") ?? 2
        guard value.isFinite, value >= 1 else { throw CLIError("--hr-smoothing is 1 second or more") }
        return value
    }

    static func printBoard() {
        print("WAVE GAME (--game): each word in a round has its own line of breaths")
        for (pattern, rank) in zip(WaveGame.patterns(breaths: 2), ["likeliest word", "2nd", "3rd", "4th"]) {
            let code = String(pattern.map(\.rawValue))
            print("  \(code)  \(Describe.pattern(pattern).padding(toLength: 12, withPad: " ", startingAt: 0)) \(rank)")
        }
        print("  First round: \(PhraseBoard.gameOrder.prefix(4).joined(separator: " · ")). Stay still for new words.\n")
        print("PHRASES: breathe the shortcut, then pause until the word ends, with nothing said yet")
        for phrase in PhraseBoard.phrases {
            let breaths = "\(phrase.breaths) breath\(phrase.breaths == 1 ? "" : "s")"
            print("  \(phrase.shortcut.padding(toLength: 3, withPad: " ", startingAt: 0)) \(phrase.code.padding(toLength: 8, withPad: " ", startingAt: 0)) \(breaths.padding(toLength: 10, withPad: " ", startingAt: 0)) \(phrase.text)")
        }
        print("  SOS ...---...  \"\(PhraseBoard.emergency)\" (twice)\n")
        print("COMMANDS")
        print("  ..--  accept the highlighted suggestion (or finish the word as typed)")
        print("  ---.  next suggestion")
        print("  .-.-  say the whole sentence again, then start a new one")
        print("  ----  UNDO: take back the last letter of the word, or else the last word said")
        print("        (spacebar or the phone's hold button: hold one breath 9 s or more, in Morse or the wave game)\n")
        print("TIMING: dot = deep 1–2 s inhale · dash = slow 5–6 s inhale · relax the exhale after each")
        print("        a letter ends after a pause (7 s on heart rate, 5 s with the spacebar)")
        print("        a word ends and is spoken after a longer pause (16 s on heart rate, 10 s with the spacebar)\n")
        print("MORSE")
        let letters = MorseTable.codes.keys.filter(\.isLetter).sorted()
        for row in stride(from: 0, to: letters.count, by: 6) {
            print("  " + letters[row..<min(row + 6, letters.count)].map {
                "\($0) \(MorseTable.codes[$0]!)".padding(toLength: 9, withPad: " ", startingAt: 0)
            }.joined())
        }
    }
}
