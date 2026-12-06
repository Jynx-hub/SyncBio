import Foundation
import BreathCore
import BreathLink

/// Turns what the engine does into messages for the `--web` page. It reads the engine; it never changes detection.
///
/// Wave points go out as deltas: each `frame` carries only the points since the last one, and the model keeps the
/// ones it has sent (the last `traceSeconds`) so a page that joins late gets the same wave in its `snapshot`.
public final class LiveViewModel {
    public let label: String
    public let source: LiveViewSource
    public let speed: Double
    /// The phone and the band (live only); set by the caller before each frame.
    public var link: LinkStatus?
    public var traceSeconds = 40.0
    /// Breaths older than this drop out of the snapshot.
    public var breathSeconds = 90.0
    public var logLimit = 50

    private var trace: [(t: Double, v: Double)] = []
    private var breaths: [ViewBreath] = []
    private var log: [ViewLogLine] = []
    private var finished: ViewFinish?

    public init(label: String, source: LiveViewSource, speed: Double = 1) {
        self.label = label
        self.source = source
        self.speed = speed
    }

    /// The page's message for one engine output, or nil for those it doesn't show (buzz, word gap). `text` is the
    /// line the terminal prints for it, so both screens say the same thing.
    public func message(for output: EngineOutput, engine: BreathTalkEngine, text: String?) -> LiveViewMessage? {
        let t = engine.now
        switch output {
        case .symbol(let symbol, let breath):
            let view = ViewBreath(t: t, start: breath.start, end: breath.end, kind: Self.kind(symbol.kind),
                                  uncertain: symbol.uncertain, measure: symbol.measure, width: breath.width,
                                  peak: breath.peak, origin: breath.origin == .direct ? "direct" : "detected",
                                  text: text ?? "", confidence: breath.confidence)
            breaths.append(view)
            breaths.removeAll { $0.end < t - breathSeconds }
            record(t, "breath", view.text)
            return LiveViewMessage("breath", view)
        case .decoded(let decoded):
            guard let text else { return nil }
            let kind: String
            var letter: String?
            switch decoded {
            case .letter(let c, _):
                kind = "letter"
                letter = String(engine.composer.lastLetter ?? c)
            case .command: kind = "command"
            case .sos: kind = "sos"
            case .invalid: kind = "invalid"
            case .idle: kind = "idle"
            case .wordGap: return nil
            }
            record(t, "decoded", text)
            return LiveViewMessage("decoded", ViewDecoded(t: t, kind: kind, letter: letter, text: text))
        case .game(let event):
            guard let text else { return nil }
            let (kind, word): (String, String?) = switch event {
            case .round: ("round", nil)
            case .step: ("step", nil)
            case .picked(let choice, _): ("picked", choice.text)
            case .reset: ("reset", nil)
            case .idle: ("idle", nil)
            case .preview(let choice): ("preview", choice.text)
            case .replyBreath: ("replyBreath", nil)
            case .started: ("started", nil)
            case .notStarted: ("notStarted", nil)
            case .stopped: ("stopped", nil)
            }
            record(t, "game", text)
            return LiveViewMessage("game", ViewGameEvent(t: t, kind: kind, word: word, text: text))
        case .effect(.speak(let spoken)):
            record(t, "speak", "SPEAK \"\(spoken)\"")
            return LiveViewMessage("speak", ViewText(t: t, text: spoken))
        case .effect(.buzz):
            return nil
        case .effect(.cueStart):
            return note("settled, start breathing", engine: engine)
        case .signalChanged(let signal):
            record(t, "signal", "source → \(signal.rawValue)")
            return LiveViewMessage("signal", ViewSignal(t: t, source: signal.rawValue))
        case .signal(let notice):
            return note(notice.text, engine: engine)
        case .undo(let result):
            return note(result.text, engine: engine)
        }
    }

    /// Something the source reported (the phone connected, a token was minted).
    public func note(_ text: String, engine: BreathTalkEngine) -> LiveViewMessage {
        record(engine.now, "note", text)
        return LiveViewMessage("note", ViewText(t: engine.now, text: text))
    }

    /// The current state plus the wave points since the last frame.
    public func frame(_ engine: BreathTalkEngine) -> LiveViewMessage {
        let last = trace.last?.t ?? -.infinity
        let fresh = engine.pipeline.detector.trace.filter { $0.time > last }.map { (t: Self.round($0.time), v: Self.round($0.value)) }
        trace += fresh
        if let newest = trace.last?.t, let cut = trace.firstIndex(where: { $0.t > newest - traceSeconds }), cut > 0 {
            trace.removeFirst(cut)
        }
        return LiveViewMessage("frame", ViewFrame(state: state(engine), trace: fresh.map { [$0.t, $0.v] }))
    }

    /// Everything a page needs to draw the run so far: the wave already sent, recent breaths, the log, the state.
    public func snapshot(_ engine: BreathTalkEngine) -> LiveViewMessage {
        LiveViewMessage("snapshot", ViewSnapshot(label: label, source: source, speed: speed, state: state(engine),
                                                 trace: trace.map { [$0.t, $0.v] }, breaths: breaths, log: log,
                                                 finished: finished))
    }

    public func finish(spoken: [String]) -> LiveViewMessage {
        let finish = ViewFinish(spoken: spoken)
        finished = finish
        return LiveViewMessage("finish", finish)
    }

    public func state(_ engine: BreathTalkEngine) -> LiveViewState {
        let detector = engine.pipeline.detector
        let gate = engine.pipeline.quality
        let composer = engine.composer
        let now = engine.now
        let level = gate.level(at: now)
        let snr = gate.lastSNR.flatMap { now - $0.time <= 10 ? $0.db : nil }
        let beatAge = gate.lastBeatTime.map { max(0, now - $0) }
        let quality = ViewQuality(level: level.rawValue, bad: level == .bad, snrDb: snr, beatAgeSeconds: beatAge,
                                  score: QualityScore.score(level: level, snrDb: snr, beatAge: beatAge,
                                                            staleSeconds: gate.staleSeconds),
                                  snrUnknown: gate.snrUnknown(at: now) ? true : nil)
        // A shortcut word waits out the longer phrase gap, as the terminal and the phone count it.
        let wordGap = engine.decoder.wordGapRemaining(now: now, holdForPhrase: composer.phraseCandidate != nil)
        let phrase = engine.phraseCountdown.map {
            ViewPhrase(shortcut: $0.entry.shortcut, text: $0.entry.text, remaining: $0.speaksIn,
                       breatheWithin: $0.startBreathWithin)
        }
        return LiveViewState(
            t: now, mode: engine.config.mode == .game ? "game" : "morse",
            hasBeats: gate.lastBeatTime != nil, settling: engine.isSettling,
            settleProgress: detector.settleProgress, settleSeconds: detector.effectiveSettleSeconds,
            thresholdHigh: detector.thresholdHigh, thresholdLow: detector.thresholdLow, sigma: detector.sigma,
            heartRate: engine.pipeline.heartRate, activeSignal: engine.pipeline.activeSignal?.rawValue, quality: quality,
            pending: engine.isPending,
            inhaleSeconds: (engine.inhaleStartedAt ?? detector.pendingSince).map { now - $0 },
            letterGapRemaining: engine.decoder.letterGapRemaining(now: now), wordGapRemaining: wordGap,
            symbols: engine.decoder.symbols.map { ViewSymbol(kind: Self.kind($0.kind), uncertain: $0.uncertain) },
            word: composer.currentWord, sentence: composer.sentence,
            suggestions: composer.suggestions.map { ViewSuggestion(text: $0.text, isPhrase: $0.isPhrase, breathsSaved: $0.breathsSaved) },
            selected: composer.selected, phrase: phrase,
            game: engine.config.mode == .game ? Self.game(engine) : nil,
            link: link, signal: Self.signal(engine))
    }

    /// The signal checks: waiting for steady beats, reading or holding, and the beat coverage behind it.
    static func signal(_ engine: BreathTalkEngine) -> ViewSignalState {
        let pipeline = engine.pipeline
        let watch = pipeline.watch
        let state = watch.isHolding ? "holding" : watch.isWaitingForSteadyBeats ? "waitingForSteadyBeats" : "reading"
        let end = engine.now - watch.config.deliveryLag
        let coverage = pipeline.coverage.firstTime == nil ? nil
            : pipeline.coverage.coverage(from: end - watch.config.steadySeconds, to: end)
        let gap = pipeline.coverage.lastTime.map { max(0, engine.now - $0) }
        return ViewSignalState(state: state, coverage: coverage.map(round), beatGapSeconds: gap.map(round),
                               heldBreaths: pipeline.heldBreaths, settleRestarts: pipeline.detector.settleRestarts)
    }

    private static func game(_ engine: BreathTalkEngine) -> ViewGame {
        let game = engine.game
        let ball = engine.ball
        let score = game.score
        var view = ViewGame(
            choices: game.choices.map { ViewChoice(text: $0.text, isPhrase: $0.isPhrase, pattern: $0.pattern.map(kind)) },
            remaining: game.remaining, breaths: game.breaths.map(kind),
            ball: ViewBall(segment: ball.segment, forming: ball.forming, height: ball.height, leaning: ball.leaning.map(kind)),
            page: game.page, target: game.target, challenge: game.config.challenge,
            score: ViewScore(hits: score.hits, misses: score.misses, streak: score.streak, bestStreak: score.bestStreak,
                             secondsPerWord: score.secondsPerWord),
            stepRemaining: game.stepRemaining(now: engine.now), refreshRemaining: game.refreshRemaining(now: engine.now))
            .scanning(game, now: engine.now)
        view.started = game.started
        view.reading = engine.scanReading
        return view
    }

    private func record(_ t: Double, _ kind: String, _ text: String) {
        log.append(ViewLogLine(t: t, kind: kind, text: text))
        if log.count > logLimit { log.removeFirst(log.count - logLimit) }
    }

    private static func kind(_ kind: SymbolKind) -> String { kind == .dot ? "dot" : "dash" }

    /// Three decimals: plenty for a 10 Hz wave in bpm, and it keeps the JSON small.
    private static func round(_ x: Double) -> Double { (x * 1000).rounded() / 1000 }
}

/// A 0–100 signal score for the screen. Display only: detection uses `QualityGate`'s levels, and the bad-signal
/// warning keys off its `.bad`, not this number.
///
/// With a fresh SNR reading it maps 2.5 dB → 0 and 10 dB → 100 (the gate's 5 dB "bad" is 33 and 7.5 dB "good" is 67).
/// Without SNR it stands in for the level: good 80, fair 50, bad 15. No beat for longer than the gate allows caps it
/// at 10.
public enum QualityScore {
    public static func score(level: QualityGate.Level, snrDb: Double?, beatAge: Double?, staleSeconds: Double = 5) -> Int? {
        let base: Double
        if let snrDb {
            base = min(1, max(0, (snrDb - 2.5) / 7.5)) * 100
        } else {
            switch level {
            case .unknown: return nil
            case .good: base = 80
            case .fair: base = 50
            case .bad: base = 15
            }
        }
        let capped = (beatAge ?? 0) > staleSeconds ? min(base, 10) : base
        return Int(capped.rounded())
    }
}

extension ViewGame {
    /// The scan fields, filled in scan mode only.
    func scanning(_ game: WaveGame, now: Double) -> ViewGame {
        guard let cursor = game.cursor else { return self }
        var view = self
        view.select = SelectMode.scan.rawValue
        view.lit = game.scanLit
        view.litRemaining = game.scanStepRemaining(now: now)
        view.dwell = cursor.dwell
        view.confirm = game.isConfirmScan ? ScanCursor.confirmLabels : nil
        return view
    }
}
