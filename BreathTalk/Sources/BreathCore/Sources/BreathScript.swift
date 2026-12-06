import Foundation

/// The text a simulated user breathes.
///
/// Syntax: letters and digits are spelled; a space is a word gap; `{ACCEPT}`, `{NEXT}`, `{SPEAK}`, `{UNDO}`, `{SOS}` send those
/// codes; `{PAUSE 12}` breathes normally for 12 s; `[.-..]` sends a raw code. In the wave game, `{PICK 3}` picks the
/// round's third choice (scanning: waits for it to light, then one breath; otherwise breathes its line), and
/// `{BREATHE}` is one short breath right away.
public enum BreathScript {
    public enum Token: Sendable, Equatable {
        case code(String, label: String)
        case wordGap
        case pause(Double)
        /// Pick the round's nth choice, from 1.
        case pick(Int)
        /// One breath now.
        case breathe
    }

    public enum ParseError: Error, Equatable, CustomStringConvertible {
        case unknownCharacter(Character)
        case unknownCommand(String)
        case badCode(String)

        public var description: String {
            switch self {
            case .unknownCharacter(let c): "no Morse code for \"\(c)\""
            case .unknownCommand(let s): "unknown command {\(s)}; use ACCEPT, NEXT, SPEAK, SOS, UNDO, PAUSE n, PICK n or BREATHE"
            case .badCode(let s): "raw code [\(s)] must be dots and dashes"
            }
        }
    }

    public static func parse(_ text: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(text)
        var i = 0
        func read(until end: Character) -> String {
            var s = ""
            i += 1
            while i < chars.count, chars[i] != end { s.append(chars[i]); i += 1 }
            return s
        }
        while i < chars.count {
            let c = chars[i]
            switch c {
            case " ":
                if tokens.last != .wordGap { tokens.append(.wordGap) }
            case "{":
                let body = read(until: "}").trimmingCharacters(in: .whitespaces).uppercased()
                let parts = body.split(separator: " ")
                switch parts.first.map(String.init) ?? "" {
                case "ACCEPT": tokens.append(.code(Command.accept.code, label: "{ACCEPT}"))
                case "NEXT": tokens.append(.code(Command.next.code, label: "{NEXT}"))
                case "SPEAK": tokens.append(.code(Command.speak.code, label: "{SPEAK}"))
                case "SOS": tokens.append(.code(MorseTable.sos, label: "{SOS}"))
                case "UNDO": tokens.append(.code(Command.undo.code, label: "{UNDO}"))
                case "PAUSE":
                    guard parts.count == 2, let seconds = Double(parts[1]) else { throw ParseError.unknownCommand(body) }
                    tokens.append(.pause(seconds))
                case "PICK":
                    guard parts.count == 2, let n = Int(parts[1]), n >= 1 else { throw ParseError.unknownCommand(body) }
                    tokens.append(.pick(n))
                case "BREATHE":
                    guard parts.count == 1 else { throw ParseError.unknownCommand(body) }
                    tokens.append(.breathe)
                default: throw ParseError.unknownCommand(body)
                }
            case "[":
                let code = read(until: "]")
                guard !code.isEmpty, code.allSatisfy({ $0 == "." || $0 == "-" }) else { throw ParseError.badCode(code) }
                tokens.append(.code(code, label: "[\(code)]"))
            default:
                guard let code = MorseTable.code(for: c) else { throw ParseError.unknownCharacter(c) }
                tokens.append(.code(code, label: String(c).uppercased()))
            }
            i += 1
        }
        return tokens
    }

    /// The letters and spaces a script spells (commands not included).
    public static func expectedText(_ tokens: [Token]) -> String {
        tokens.reduce(into: "") { text, token in
            switch token {
            case .code(_, let label) where label.count == 1: text += label
            case .wordGap: text += " "
            default: break
            }
        }.trimmingCharacters(in: .whitespaces)
    }
}

/// A simulated user breathing a script into the real engine, reacting to it the way the plan's workflow asks:
/// after each breath, wait for "ready" (the breath shows up); after a letter's last breath, breathe normally until the
/// letter appears; after a word, until it is spoken. Timing feedback is what keeps letters and words apart, so an
/// open-loop timer would test the wrong thing. In game mode a code (`[.-]`) is one word's breaths, and it ends when the
/// game picks a word.
public final class BreathSimulation {
    /// Breath timing, defaults from the plan (§2): dot 1–2 s, dash 5–6 s, relaxed exhale, then wait for "ready".
    public struct Timing: Sendable {
        /// Normal breathing first, so the detector can measure the resting noise level.
        public var leadIn = 35.0
        public var dotInhale = 1.5
        public var dashInhale = 5.5
        public var dotDepth = 2.5
        public var dashDepth = 3.0
        /// The relaxed exhale after each deliberate inhale, before checking for "ready".
        public var exhale = 3.0
        /// Time between a cue (ready, letter shown, word spoken) and acting on it.
        public var reaction = 0.8
        public var readyTimeout = 12.0
        public var letterTimeout = 25.0
        public var wordTimeout = 35.0
        /// Normal breathing after the script, so the last word gap passes.
        public var tail = 20.0
        public var normalPeriod = 4.0
        public var normalDepth = 0.5
        /// Random variation in durations and depths, as a fraction.
        public var jitter = 0.08

        public init() {}
    }

    public struct Result: Sendable {
        public var events: [SourceEvent]
        public var breaths: [ScheduledBreath]
        public var expectedText: String
        public var duration: Double
    }

    private let timing: Timing
    private var body: SyntheticPhysiology
    private var heartRate: BandHREmulator
    private var ppg: SyntheticPPG
    private var rng: SeededRandom
    private let engine: BreathTalkEngine
    private var events: [SourceEvent] = []
    private var breaths: [ScheduledBreath] = []
    private var nextNormalBreath = 0.0
    private var steps = 0
    private var symbolsSeen = 0
    private var lettersSeen = 0
    private var wordGapsSeen = 0

    public static func run(script: String, physiology: SyntheticPhysiology.Config = .init(), timing: Timing = .init(),
                           seed: UInt64 = 1, engine: BreathTalkEngine.Config = .init()) throws -> Result {
        let tokens = try BreathScript.parse(script)
        let simulation = BreathSimulation(physiology: physiology, timing: timing, seed: seed, engine: engine)
        simulation.perform(tokens)
        return Result(events: simulation.events, breaths: simulation.breaths,
                      expectedText: BreathScript.expectedText(tokens), duration: simulation.body.time)
    }

    private init(physiology: SyntheticPhysiology.Config, timing: Timing, seed: UInt64, engine: BreathTalkEngine.Config) {
        self.timing = timing
        var rng = SeededRandom(seed: seed)
        body = SyntheticPhysiology(config: physiology, rng: &rng)
        heartRate = BandHREmulator(smoothingSeconds: physiology.hrSmoothingSeconds)
        var ppgConfig = SyntheticPPG.Config()
        ppgConfig.pulsePerLitre = physiology.ppgPulsePerLitre
        ppgConfig.baselinePerLitre = physiology.ppgBaselinePerLitre
        ppg = SyntheticPPG(config: ppgConfig, seed: seed)
        self.rng = rng
        self.engine = BreathTalkEngine(config: engine)
    }

    private var time: Double { body.time }

    private func perform(_ tokens: [BreathScript.Token]) {
        breatheNormally(for: timing.leadIn)
        breatheNormally(until: { self.engine.pipeline.detector.sigma != nil }, timeout: 30)
        // The wave game waits for a start: the simulated user presses Go once the band is ready. Scan and cross-off start with
        // the deep breath instead, as on the band, so a replay of these beats (sim's panel) starts too.
        if engine.config.mode == .game, engine.config.game.select != .code {
            // A breath that wasn't deep enough: try again, as a person would.
            for _ in 0..<3 where !engine.game.started {
                breatheDeliberately(dash: true)
                breatheNormally(until: { self.engine.game.started && !self.engine.isPending }, timeout: timing.readyTimeout)
                breatheNormally(for: timing.reaction)
            }
        }
        _ = engine.start()
        for token in tokens {
            switch token {
            case .code(let code, _):
                let lettersBefore = lettersSeen
                for (k, symbol) in code.enumerated() {
                    let symbolsBefore = symbolsSeen
                    breatheDeliberately(dash: symbol == "-")
                    if k < code.count - 1 {
                        rest(until: { self.symbolsSeen > symbolsBefore && !self.engine.isPending }, timeout: timing.readyTimeout)
                        rest(for: timing.reaction)
                    }
                }
                // The game picks a word at its last breath's peak, with heart rate still falling: wait for "ready" as
                // between breaths, or the next word's first breath lands on that tail. A Morse letter already shows
                // only after the trace is down, so Morse keeps its cue (and its sweep numbers) as they were.
                let game = engine.config.mode == .game
                breatheNormally(until: { self.lettersSeen > lettersBefore && !(game && self.engine.isPending) },
                                timeout: timing.letterTimeout)
                breatheNormally(for: timing.reaction)
            case .wordGap:
                // A wave-game word ends on its own when its last breath counts; a space only separates words to read.
                guard engine.config.mode == .morse else { continue }
                let gapsBefore = wordGapsSeen
                breatheNormally(until: { self.wordGapsSeen > gapsBefore }, timeout: timing.wordTimeout)
                breatheNormally(for: timing.reaction)
            case .pause(let seconds):
                breatheNormally(for: seconds)
            case .pick(let n):
                pick(n - 1)
            case .breathe:
                let symbolsBefore = symbolsSeen
                breatheDeliberately(dash: false)
                breatheNormally(until: { self.symbolsSeen > symbolsBefore && !self.engine.isPending }, timeout: timing.readyTimeout)
                breatheNormally(for: timing.reaction)
            }
        }
        breatheNormally(for: timing.tail)
    }

    /// `{PICK n}`: scanning, wait until the choice is freshly lit with nothing forming, then one short breath and wait
    /// for the pick; otherwise breathe the choice's line, like a raw code.
    private func pick(_ index: Int) {
        let lettersBefore = lettersSeen
        let game = engine.game
        if game.config.select == .crossoff, game.choices.indices.contains(index) {
            pickCrossOff(game.choices[index].pattern)
        } else if game.cursor != nil, !game.isConfirmScan {
            breatheNormally(until: {
                let game = self.engine.game
                guard game.scanLit == index, !self.engine.isPending, let left = game.scanStepRemaining(now: self.engine.now)
                else { return false }
                return game.timing.scanDwell - left < 1
            }, timeout: 4 * Double(max(1, game.choices.count)) * game.timing.scanDwell)
            breatheNormally(for: timing.reaction)
            breatheDeliberately(dash: false)
        } else if game.choices.indices.contains(index) {
            for (k, kind) in game.choices[index].pattern.enumerated() {
                let symbolsBefore = symbolsSeen
                breatheDeliberately(dash: kind == .dash)
                if k < game.choices[index].pattern.count - 1 {
                    rest(until: { self.symbolsSeen > symbolsBefore && !self.engine.isPending }, timeout: timing.readyTimeout)
                    rest(for: timing.reaction)
                }
            }
        } else {
            return
        }
        breatheNormally(until: { self.lettersSeen > lettersBefore && !self.engine.isPending }, timeout: timing.letterTimeout)
        breatheNormally(for: timing.reaction)
    }

    /// Cross-off: for each beat of the code, wait for its window to open (and a moment to react), then one short
    /// deliberate breath for B, or carry on breathing normally through it for H.
    private func pickCrossOff(_ pattern: [SymbolKind]) {
        for (beat, kind) in pattern.enumerated() {
            breatheNormally(until: {
                let game = self.engine.game
                guard let round = game.beats, round.clock.open == beat else { return false }
                return game.timing.beatSeconds - round.clock.remaining(at: self.engine.now) >= self.timing.reaction
            }, timeout: 4 * engine.game.timing.beatSeconds)
            if kind == .dot { breatheDeliberately(dash: false) }
        }
    }

    private func vary(_ x: Double) -> Double { x * (1 + timing.jitter * rng.gaussian()) }

    private func breatheDeliberately(dash: Bool) {
        // Finish the exhale first, as the coaching says, instead of stacking the deep breath on a normal one.
        while body.isInhaling || body.volume > 0.15 { step(breathing: false) }
        let inhale = vary(dash ? timing.dashInhale : timing.dotInhale)
        body.startBreath(inhale: inhale, depth: vary(dash ? timing.dashDepth : timing.dotDepth), deliberate: true)
        breaths.append(body.current!)
        let end = time + inhale + timing.exhale
        while time < end { step(breathing: false) }
        nextNormalBreath = time
    }

    private func breatheNormally(for seconds: Double) {
        let end = time + seconds
        while time < end { step(breathing: true) }
    }

    private func breatheNormally(until done: () -> Bool, timeout: Double) {
        let end = time + timeout
        while time < end, !done() { step(breathing: true) }
    }

    private func rest(for seconds: Double) {
        let end = time + seconds
        while time < end { step(breathing: false) }
    }

    private func rest(until done: () -> Bool, timeout: Double) {
        let end = time + timeout
        while time < end, !done() { step(breathing: false) }
    }

    private func step(breathing: Bool) {
        if breathing, !body.isInhaling, time >= nextNormalBreath {
            let period = vary(timing.normalPeriod)
            body.startBreath(inhale: period * 0.4, depth: vary(timing.normalDepth), deliberate: false)
            breaths.append(body.current!)
            nextNormalBreath = time + period
        }
        let streams = body.config.streams
        let samples = body.advance(rng: &rng)
        ppg.lungVolume = body.volume
        for sample in samples {
            if streams.contains(.ppg) { for value in ppg.push(sample) { record(.sample(value)) } }
            if streams.contains(.hr) { for hr in heartRate.push(sample) { record(.sample(hr)) } }
            if case .bbi = sample, !streams.contains(.bbi) { continue }
            record(.sample(sample))
        }
        if streams.contains(.ppg) { for value in ppg.advance(to: time) { record(.sample(value)) } }
        steps += 1
        if steps % 2 == 0 { record(.tick(time)) }
    }

    private func record(_ event: SourceEvent) {
        events.append(event)
        for output in engine.handle(event) {
            switch output {
            case .symbol: symbolsSeen += 1
            case .decoded(.wordGap): wordGapsSeen += 1
            case .decoded(.idle): break
            case .decoded: lettersSeen += 1
            // In the wave game a code ends with a pick, or with the ball sent back to the start.
            case .game(.picked), .game(.reset): lettersSeen += 1
            case .game, .effect, .signalChanged, .signal, .undo: break
            }
        }
    }
}

/// Synthetic heartbeats for a script, played through the real detector.
public struct ScriptedSource: SignalSource {
    public let script: String
    public let simulation: BreathSimulation.Result
    /// Playback speed; nil replays as fast as possible.
    public var speed: Double?

    public init(script: String, physiology: SyntheticPhysiology.Config = .init(), timing: BreathSimulation.Timing = .init(),
                seed: UInt64 = 1, engine: BreathTalkEngine.Config = .init(), speed: Double? = nil) throws {
        self.script = script
        simulation = try BreathSimulation.run(script: script, physiology: physiology, timing: timing, seed: seed, engine: engine)
        self.speed = speed
    }

    public var label: String { "sim \"\(script)\"" }

    public func allEvents() -> [SourceEvent] { simulation.events }

    public func events() -> AsyncStream<SourceEvent> {
        Playback.stream(simulation.events, speed: speed)
    }
}

/// Shared by the scripted and replay sources: merge ticks in, and pace events in real time.
public enum Playback {
    public static func merge(_ samples: [SensorSample], tickInterval: Double, until end: Double) -> [SourceEvent] {
        guard let first = samples.first?.time else { return [] }
        var out: [SourceEvent] = []
        out.reserveCapacity(samples.count + Int((end - first) / tickInterval) + 1)
        var tick = (first / tickInterval).rounded(.up) * tickInterval
        for sample in samples {
            while tick < sample.time {
                out.append(.tick(tick))
                tick += tickInterval
            }
            out.append(.sample(sample))
        }
        while tick <= end {
            out.append(.tick(tick))
            tick += tickInterval
        }
        return out
    }

    public static func stream(_ events: [SourceEvent], speed: Double?) -> AsyncStream<SourceEvent> {
        AsyncStream { continuation in
            let task = Task {
                let clock = ContinuousClock()
                let started = clock.now
                let firstTime = events.first.map(time(of:)) ?? 0
                for event in events {
                    if Task.isCancelled { break }
                    if let speed, speed > 0 {
                        let due = started + .seconds((time(of: event) - firstTime) / speed)
                        if due > clock.now { try? await Task.sleep(until: due, clock: clock) }
                    }
                    continuation.yield(event)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func time(of event: SourceEvent) -> Double {
        switch event {
        case .sample(let s): s.time
        case .breath(let b): b.end
        case .activity(_, let t): t
        case .tick(let t): t
        }
    }
}
