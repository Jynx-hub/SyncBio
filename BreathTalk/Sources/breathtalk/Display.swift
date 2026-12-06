import Foundation
import BreathCore

protocol Display: AnyObject {
    func start(label: String)
    func show(_ output: EngineOutput, engine: BreathTalkEngine)
    /// Something the source reported (live: the phone connected, a token was minted).
    func note(_ text: String, engine: BreathTalkEngine)
    /// The source's own status line (live: the phone and the band).
    var status: String? { get set }
    func frame(_ engine: BreathTalkEngine)
    func finish(spoken: [String])
}

enum Describe {
    /// What to do once the band settles: the wave game waits for one deep breath (or Enter, the Go button), Morse
    /// starts on the next breath.
    static func startHint(_ engine: BreathTalkEngine) -> String {
        engine.config.mode == .game && !engine.game.started ? GoKey.startHint : "start breathing"
    }

    static func time(_ t: Double) -> String { String(format: "[%6.1fs]", t) }

    static func symbol(_ symbol: Symbol, _ breath: BreathEvent, game: Bool = false, crossOff: Bool = false, inhaleExhale: Bool = false) -> String {
        if crossOff {
            let detail = breath.origin == .direct
                ? String(format: "held %.1f s", breath.width)
                : String(format: "climb %.1f s, rise %.1f s, width %.1f s, peak %.1fσ", breath.climb, breath.rise, breath.width, breath.peak)
            return CrossOffScreen.breathLine(symbol, inhaleExhale: inhaleExhale, direct: breath.origin == .direct, detail: detail) + confidence(breath)
        }
        let name = game ? (symbol.kind == .dot ? "short" : "long ") : symbol.kind == .dot ? "dot  ·" : "dash –"
        let detail = breath.origin == .direct
            ? String(format: "held %.1f s", breath.width)
            : String(format: "climb %.1f s, rise %.1f s, width %.1f s, peak %.1fσ", breath.climb, breath.rise, breath.width, breath.peak)
        return "breath → \(name)  (\(detail))\(symbol.uncertain ? "  uncertain" : "")" + confidence(breath)
    }

    /// Appended to a detected breath's line: "  confidence 0.82" (`BreathConfidence`).
    static func confidence(_ breath: BreathEvent) -> String {
        guard breath.origin == .detected, let confidence = breath.confidence else { return "" }
        return String(format: "  confidence %.2f", confidence)
    }

    static func decoded(_ output: DecoderOutput, composer: Composer) -> String? {
        switch output {
        case .letter(let c, _):
            if let chosen = composer.lastLetter, chosen != c { "letter \(c) → \(chosen) (an uncertain breath; \(chosen) fits a known word)" } else { "letter \(c)" }
        case .command(let c): "command \(String(describing: c).uppercased())"
        case .sos: "SOS"
        case .invalid(let code): "no letter for \(code) (ignored)"
        case .wordGap: nil
        case .idle: "sentence over (long pause)"
        }
    }

    /// A breath pattern as the wave game says it: "short·long".
    static func pattern(_ pattern: [SymbolKind]) -> String {
        pattern.map { $0 == .dot ? "short" : "long" }.joined(separator: "·")
    }

    /// The wave game's event lines; cross-off words them in beats (B/H), never as hills or short/long.
    static func game(_ event: GameEvent, crossOff game: WaveGame?) -> String? {
        guard let game else { return Describe.game(event) }
        switch event {
        case .round:
            return nil  // the crossoff: line lists the options and their codes
        case .step:
            return nil  // the beat verdict line says what counted and what was crossed off
        case .picked(let choice, let hit):
            return "picked \"\(choice.text)\"" + (hit == true ? "  ✓ target" : hit == false ? "  ✗ not the target" : "")
        case .reset:
            return "round cleared: beats start over"
        case .preview(let choice):
            return "reply \"\(choice.text)\": next beat B says it, H cancels"
        case .replyBreath(let symbol):
            return CrossOffScreen.replyBreathLine(symbol, inhaleExhale: game.config.inhaleExhale)
        case .started:
            return CrossOffScreen.startedLine(game)
        default:
            return Describe.game(event)
        }
    }

    static func game(_ event: GameEvent) -> String? {
        switch event {
        case .round(let choices, let page, let target):
            let list = choices.enumerated().map { i, choice in
                "\(i == target ? "▸ " : "")\(choice.text) (\(pattern(choice.pattern)))"
            }.joined(separator: " · ")
            return (page > 0 ? "new words, page \(page + 1): " : "words: ") + list
        case .step(let symbol, let remaining):
            let unsure = symbol.uncertain ? " (unsure: next time go clearly shorter or longer)" : ""
            return "\(symbol.kind == .dot ? "short" : "long") breath → \(remaining.count) line\(remaining.count == 1 ? "" : "s") left\(unsure)"
        case .picked(let choice, let hit):
            return "picked \"\(choice.text)\"" + (hit == true ? "  ✓ target" : hit == false ? "  ✗ not the target" : "")
        case .reset:
            return "no next breath: the ball went back to the start"
        case .idle:
            return "sentence over (long pause)"
        case .preview(let choice):
            return "reply \"\(choice.text)\": short breath says it, long breath cancels"
        case .replyBreath(let symbol):
            return "\(symbol.kind == .dot ? "short" : "long") breath → reply server"
        case .started:
            return "started: breathe the line you want"
        case .notStarted:
            return GoKey.notStarted
        case .stopped:
            return GoKey.stopped
        }
    }

    /// Scan mode, once started: the lit option, out of how many, and its text (Say it / Back while confirming a reply).
    static func scanLit(_ game: WaveGame) -> (index: Int, count: Int, text: String, confirm: Bool)? {
        guard let index = game.scanLit else { return nil }
        let labels = game.isConfirmScan ? ScanCursor.confirmLabels : game.choices.map(\.text)
        guard labels.indices.contains(index) else { return nil }
        return (index, labels.count, labels[index], game.isConfirmScan)
    }

    static func suggestions(_ composer: Composer) -> String {
        composer.suggestions.enumerated().map { i, s in
            "\(i == composer.selected ? "▸ " : "")\(s.isPhrase ? "\"\(s.text)\"" : s.text) (saves \(s.breathsSaved))"
        }.joined(separator: " · ")
    }
}

/// One line per event, for logs, pipes and headless checks.
final class PlainDisplay: Display {
    private var noiseReported = false
    private var heldBreaths = 0
    private var lastSuggestions = ""
    private var nextStatus = 0.0
    /// Scan mode: the option last reported lit, and whether Say it / Back were the options.
    private var lastLit: (index: Int, confirm: Bool)?
    /// Scan mode: the start of the breath last reported as being read (`scanReading`), so each shows once.
    private var lastReading: Double?
    /// Cross-off: the last beat verdict printed, the late breaths reported this round, the breath last read.
    private var lastVerdict = 0
    private var lastLate = 0
    private var lastBeatReading: Double?
    var status: String?

    func start(label: String) {
        print("BreathTalk · \(label)")
    }

    func show(_ output: EngineOutput, engine: BreathTalkEngine) {
        let t = Describe.time(engine.now)
        switch output {
        case .symbol(let symbol, let breath):
            print("\(t) \(Describe.symbol(symbol, breath, game: engine.config.mode == .game, crossOff: engine.isCrossOffGame, inhaleExhale: engine.game.config.inhaleExhale))")
        case .decoded(let decoded):
            if let text = Describe.decoded(decoded, composer: engine.composer) { print("\(t) \(text)") }
            let suggestions = Describe.suggestions(engine.composer)
            if suggestions != lastSuggestions, !suggestions.isEmpty { print("\(t)   suggest: \(suggestions)") }
            lastSuggestions = suggestions
        case .game(let event):
            printVerdicts(engine)
            if let text = Describe.game(event, crossOff: engine.isCrossOffGame ? engine.game : nil) { print("\(t) \(text)") }
            if engine.config.game.select == .crossoff { crossOff(event, engine: engine, t: t) }
            if case .round(let choices, _, _) = event, let dwell = engine.game.cursor?.dwell {
                print(String(format: "%@ scan: %d options, %.1f s each; one breath picks the lit one", t, choices.count, dwell))
                lastLit = nil
            }
        case .effect(.speak(let text)):
            print("\(t) SPEAK \"\(text)\"")
        case .effect(.buzz):
            break
        case .effect(.cueStart):
            print("\(t) settled, \(Describe.startHint(engine))")
        case .signalChanged(let signal):
            print("\(t) source → \(signal.rawValue)")
        case .signal(let notice):
            print("\(t) \(notice.text)")
            if notice == .heldBreath { heldBreaths += 1 }
        case .undo(let result):
            print("\(t) \(result.text)")
        }
    }

    func note(_ text: String, engine: BreathTalkEngine) {
        print("\(Describe.time(engine.now)) \(text)")
    }

    func frame(_ engine: BreathTalkEngine) {
        let detector = engine.pipeline.detector
        if !noiseReported, let sigma = detector.sigma, let high = detector.thresholdHigh {
            noiseReported = true
            print(String(format: "%@ noise level set: σ %.1f bpm, breath threshold %.1f bpm", Describe.time(engine.now), sigma, high))
        }
        if let lit = Describe.scanLit(engine.game) {
            if lastLit?.index != lit.index || lastLit?.confirm != lit.confirm {
                print("\(Describe.time(engine.now)) lit \(lit.index + 1)/\(lit.count) \"\(lit.text)\"")
            }
            lastLit = (lit.index, lit.confirm)
        }
        printVerdicts(engine)
        if let round = engine.game.beats {
            if round.late > lastLate, let window = round.lastLateWindow {
                print("\(Describe.time(engine.now)) late breath ignored (began in beat window \(window + 1))")
            }
            lastLate = round.late
        }
        if let beat = engine.crossOffReadingBeat, let since = engine.pipeline.detector.pendingSince ?? engine.inhaleStartedAt {
            if lastBeatReading != since { print("\(Describe.time(engine.now)) reading… beat \(beat + 1)") }
            lastBeatReading = since
        }
        if let index = engine.scanReading, let since = detector.pendingSince, index < engine.game.choices.count {
            if lastReading != since { print("\(Describe.time(engine.now)) reading… \"\(engine.game.choices[index].text)\"") }
            lastReading = since
        }
        // The phone's line (live) every 10 s, so a log shows the streams' counts climbing.
        if let status, engine.now >= nextStatus {
            print("\(Describe.time(engine.now)) phone \(status)")
            nextStatus = engine.now + 10
        }
    }

    /// Cross-off's own lines: the options and their codes, and the all-hold guard.
    private func crossOff(_ event: GameEvent, engine: BreathTalkEngine, t: String) {
        let game = engine.game
        switch event {
        case .round(let choices, _, _) where !choices.isEmpty:
            let list = choices.map { "\($0.text) (\(CrossOffCodes.label($0.pattern, inhaleExhale: game.config.inhaleExhale)))" }
            print(String(format: "%@ crossoff: %d options, %d beats of %.1f s: ", t, choices.count, choices[0].pattern.count,
                         game.timing.beatSeconds) + list.joined(separator: " · "))
            lastLate = 0
        case .picked where !game.started && game.replyMenu == nil:
            print("\(t) all holds: the next word waits for a start (Go or a deep breath)")
        default:
            break
        }
    }

    /// Cross-off: one line per beat judged since the last call.
    private func printVerdicts(_ engine: BreathTalkEngine) {
        for verdict in engine.game.verdicts where verdict.serial > lastVerdict {
            lastVerdict = verdict.serial
            let t = Describe.time(engine.now)
            if verdict.symbol == .neutral {
                print("\(t) beat \(verdict.beat + 1): N (no clear inhale or exhale) → beat repeats")
                continue
            }
            let count = verdict.breaths > 0 ? " (\(verdict.breaths) breath\(verdict.breaths == 1 ? "" : "s"))" : ""
            let crossed = verdict.crossedOff.isEmpty ? "" : " · crossed off: " + verdict.crossedOff.joined(separator: ", ")
            print("\(t) beat \(verdict.beat + 1): \(verdict.symbol.rawValue)\(count) → \(verdict.left) left\(crossed)")
        }
    }

    func finish(spoken: [String]) {
        if heldBreaths > 0 { print("held back \(heldBreaths) breath\(heldBreaths == 1 ? "" : "s") during weak signal") }
        print("spoken: " + (spoken.isEmpty ? "(nothing)" : spoken.map { "\"\($0)\"" }.joined(separator: ", ")))
    }
}

private let bold = "\u{1B}[1m", dim = "\u{1B}[2m", red = "\u{1B}[31m", green = "\u{1B}[32m", yellow = "\u{1B}[33m",
            reset = "\u{1B}[0m"

/// A live panel that redraws in place.
final class PanelDisplay: Display {
    /// Dim text after the quit hint, so the presenter can tell a demo tab from a live one.
    var tag: String?
    private var label = ""
    private var log: [String] = []
    private var lastDraw = Date.distantPast
    /// Cross-off: the last beat verdict added to the log.
    private var lastVerdict = 0
    var status: String?

    func start(label: String) {
        self.label = label
        Terminal.enterAltScreen()
    }

    func show(_ output: EngineOutput, engine: BreathTalkEngine) {
        switch output {
        case .symbol(let symbol, let breath):
            log.append(Describe.symbol(symbol, breath, game: engine.config.mode == .game, crossOff: engine.isCrossOffGame,
                                       inhaleExhale: engine.game.config.inhaleExhale))
        case .decoded(let decoded): if let text = Describe.decoded(decoded, composer: engine.composer) { log.append(text) }
        case .game(let event):
            if let text = Describe.game(event, crossOff: engine.isCrossOffGame ? engine.game : nil) { log.append(text) }
            if engine.isCrossOffGame { logVerdicts(engine) }
        case .effect(.speak(let text)): log.append("SPEAK \"\(text)\"")
        case .effect(.buzz): break
        case .effect(.cueStart): log.append("\(green)settled\(reset), \(Describe.startHint(engine))")
        case .signalChanged(let signal): log.append("source → \(signal.rawValue)")
        case .signal(let notice): log.append(notice.text)
        case .undo(let result): log.append(result.text)
        }
        if log.count > 6 { log.removeFirst(log.count - 6) }
        draw(engine)
    }

    func note(_ text: String, engine: BreathTalkEngine) {
        log.append(text)
        if log.count > 6 { log.removeFirst(log.count - 6) }
        draw(engine)
    }

    func frame(_ engine: BreathTalkEngine) {
        // 20 Hz: smooth enough for the wave game's ball, light enough for any terminal.
        guard Date().timeIntervalSince(lastDraw) >= 0.05 else { return }
        if engine.isCrossOffGame { logVerdicts(engine) }
        draw(engine)
    }

    func finish(spoken: [String]) {
        Terminal.restore()
        print("BreathTalk · \(label)")
        print("spoken: " + (spoken.isEmpty ? "(nothing)" : spoken.map { "\"\($0)\"" }.joined(separator: ", ")))
    }

    /// Cross-off: one log line per beat judged since the last call.
    private func logVerdicts(_ engine: BreathTalkEngine) {
        for verdict in engine.game.verdicts where verdict.serial > lastVerdict {
            lastVerdict = verdict.serial
            log.append(CrossOffScreen.verdictLine(verdict))
        }
        if log.count > 6 { log.removeFirst(log.count - 6) }
    }

    private func draw(_ engine: BreathTalkEngine) {
        lastDraw = Date()
        let game = engine.config.mode == .game
        let detector = engine.pipeline.detector
        let now = engine.now
        var lines: [String] = []
        let crossOff = engine.isCrossOffGame
        lines.append("\(bold)BreathTalk\(reset) · \(label)\(game ? (crossOff ? " · cross-off game" : " · wave game") : "")\(dim)   q or Ctrl-C quits\(tag.map { " · " + $0 } ?? "")\(reset)")
        if let status { lines.append("phone   \(status)") }

        if let held = engine.inhaleStartedAt {
            let seconds = now - held
            let classifier = engine.config.timedClassifier
            let isDot = classifier.classify(.direct(start: held, end: now)).kind == .dot
            let kind = game ? (isDot ? "short" : "long") : (isDot ? "dot" : "dash")
            if crossOff {
                let note = engine.game.config.inhaleExhale
                    ? (seconds >= classifier.cutoff ? "counts as E (exhale)" : "counts as I (inhale)")
                    : "counts as B (breath), any length"
                lines.append(String(format: "breath  %@pressed %.1f s%@ → %@", bold, seconds, reset, note))
            } else {
                lines.append(String(format: "breath  %@inhaling %.1f s%@ → %@  (%@ from %.1f s)", bold, seconds, reset, kind,
                                    game ? "long" : "dash", classifier.cutoff))
            }
        } else if engine.pipeline.quality.lastBeatTime != nil {
            let quality = engine.pipeline.quality.level(at: now)
            let color = quality == .bad ? red : quality == .fair ? yellow : green
            let source = engine.pipeline.activeSignal?.rawValue ?? "–"
            let hr = (engine.pipeline.heartRate.map { String(format: "%.0f bpm", $0) } ?? "–") + " from \(source)"
            if engine.isHolding {
                lines.append("signal  \(red)weak signal, adjust the band\(reset) · breaths held back · heart rate \(hr)")
            } else if engine.pipeline.watch.isWaitingForSteadyBeats, engine.isSettling {
                lines.append("signal  \(yellow)adjust the band: waiting for steady beats\(reset) · heart rate \(hr)")
            } else if let sigma = detector.sigma {
                lines.append(String(format: "signal  %@%@%@ · heart rate %@ · noise σ %.1f bpm", color, quality.rawValue, reset, hr, sigma))
            } else {
                lines.append(String(format: "signal  %@settling: breathe normally %.0f/%.0f s%@ · heart rate %@", yellow,
                                    detector.settleProgress * detector.effectiveSettleSeconds, detector.effectiveSettleSeconds, reset, hr))
            }
            lines.append("trace   " + Self.sparkline(detector, width: 60, colors: (red, yellow, dim, reset)))
        } else {
            let breaths = game ? "1–2 s short, 5–6 s long" : "1–2 s dot, 5–6 s dash"
            let hint = label.hasPrefix("keys") && crossOff ? "hold space during a beat = breath (B), do nothing = hold (H)"
                : label.hasPrefix("keys") ? "hold space to inhale: \(breaths)"
                : label.hasPrefix("live") ? "waiting for beats: open the Bridge app, pair the band, tap Start"
                : "waiting for heartbeat data…"
            lines.append("breath  \(dim)\(hint)\(reset)")
        }

        lines += crossOff ? CrossOffScreen.lines(engine, keys: label.hasPrefix("keys"), style: .ansi)
            : game ? gameLines(engine) : morseLines(engine)
        lines.append("")
        lines += log.reversed().map { "\(dim)\($0)\(reset)" }
        Terminal.write("\u{1B}[H" + lines.map { $0 + "\u{1B}[K" }.joined(separator: "\n") + "\u{1B}[J")
    }

    private func morseLines(_ engine: BreathTalkEngine) -> [String] {
        let composer = engine.composer
        let now = engine.now
        var lines: [String] = []
        var status = engine.isPending ? "\(yellow)breathing in…\(reset)" : "\(green)ready\(reset)"
        if let remaining = engine.decoder.letterGapRemaining(now: now) {
            status += String(format: " · letter closes in %.1f s", remaining)
        } else if let remaining = engine.decoder.wordGapRemaining(now: now, holdForPhrase: composer.phraseCandidate != nil),
                  !composer.currentWord.isEmpty {
            status += String(format: " · word ends in %.1f s", remaining)
        }
        lines.append("status  " + status)
        let symbols = engine.decoder.symbols.map { "\($0.kind == .dot ? "·" : "–")\($0.uncertain ? "?" : "")" }.joined(separator: " ")
        lines.append("now     \(bold)\(symbols)\(reset)")
        lines.append("word    \(bold)\(composer.currentWord)\(reset)_")
        lines.append("said    " + composer.sentence.joined(separator: " · "))
        let suggestions = Describe.suggestions(composer)
        lines.append("next    " + (suggestions.isEmpty ? "\(dim)–\(reset)" : suggestions)
                     + "\(dim)   ..-- accept · ---. next · .-.- speak all · ---- undo\(reset)")
        if let countdown = engine.phraseCountdown {
            let phrase = countdown.entry
            let within = Int(countdown.startBreathWithin.rounded(.down))
            let keep = within > 0 ? "breathe within \(within) s to keep spelling" : "stay still"
            lines.append("phrase  \(bold)\(phrase.shortcut ?? "") → \"\(phrase.text)\"\(reset) in \(Int(countdown.speaksIn.rounded(.up))) s"
                         + "\(dim) · \(keep)\(reset)")
        } else {
            lines.append("phrase  \(dim)\(PhraseBoard.phrases.map { "\($0.shortcut) \($0.text)" }.prefix(6).joined(separator: " · ")) …\(reset)")
        }
        return lines
    }

    /// The wave game: a countdown, the challenge target and score, then one wave line per word with the ball on it.
    private func gameLines(_ engine: BreathTalkEngine) -> [String] {
        let game = engine.game
        let now = engine.now
        var lines: [String] = []
        var status = engine.isRelaxing ? "\(green)counted\(reset), relax the exhale"
            : engine.isPending ? "\(yellow)breathing in…\(reset)" : "\(green)ready\(reset)"
        if engine.isHolding {
            status = "\(red)weak signal\(reset) · the words wait until the signal is back"
        } else if engine.isSettling {
            status = "\(yellow)settling\(reset) · the words wait until breaths can be found"
        } else if let lit = Describe.scanLit(game) {
            status = engine.scanReading.map { "\(yellow)reading…\(reset) \(bold)\"\(game.choices[$0].text)\"\(reset)" }
                ?? (engine.isPending ? "\(yellow)holding while your breath shows…\(reset)"
                : "lit \(bold)\"\(lit.text)\"\(reset) · breathe now to pick"
                + (game.scanStepRemaining(now: now).map { " · next in \(Int($0.rounded(.up))) s" } ?? ""))
        } else if let left = game.stepRemaining(now: now) {
            status += " · next breath within \(Int(left.rounded(.up))) s, or the ball goes back"
        } else if let left = game.refreshRemaining(now: now) {
            status += " · new words in \(Int(left.rounded(.up))) s"
        }
        lines.append("status  " + status)
        if game.config.challenge {
            let target = game.target.flatMap { game.choices.indices.contains($0) ? game.choices[$0].text : nil }
            let score = game.score
            var tally = "\(score.hits)/\(score.hits + score.misses) hit · streak \(score.streak) (best \(score.bestStreak))"
            if let seconds = score.secondsPerWord { tally += " · \(Int(seconds.rounded())) s a word" }
            lines.append("target  \(yellow)▸\(reset) " + (target.map { "breathe \(bold)\"\($0)\"\(reset)" } ?? "–") + "   \(dim)\(tally)\(reset)")
        }
        lines.append("")
        lines += WaveRows.rows(engine, style: (bold, dim, green, yellow, reset))
        lines.append("")
        lines.append("said    " + engine.composer.sentence.joined(separator: " · "))
        lines.append("\(dim)narrow hill = short breath, wide hill = long; each breath moves the ball along the lines that match\(reset)")
        return lines
    }

    /// The detector trace over the last 30 s, colored by threshold (shared with the accuracy panel).
    static func sparkline(_ detector: BreathEventDetector, width: Int, colors: (String, String, String, String)) -> String {
        let blocks = Array("▁▂▃▄▅▆▇█")
        guard let last = detector.trace.last?.time else { return "" }
        let span = 30.0
        let high = detector.thresholdHigh ?? 4
        let low = detector.thresholdLow ?? 2
        var buckets = [Double](repeating: -.infinity, count: width)
        for point in detector.trace where point.time > last - span {
            let i = min(width - 1, Int((point.time - (last - span)) / span * Double(width)))
            buckets[i] = max(buckets[i], point.value)
        }
        return buckets.map { v -> String in
            guard v.isFinite else { return " " }
            let level = min(blocks.count - 1, max(0, Int(v / (high * 1.5) * Double(blocks.count))))
            let color = v >= high ? colors.0 : v >= low ? colors.1 : colors.2
            return color + String(blocks[level]) + colors.3
        }.joined()
    }
}
