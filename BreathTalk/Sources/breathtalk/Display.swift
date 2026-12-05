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
    static func time(_ t: Double) -> String { String(format: "[%6.1fs]", t) }

    static func symbol(_ symbol: Symbol, _ breath: BreathEvent) -> String {
        let name = symbol.kind == .dot ? "dot  ·" : "dash –"
        let detail = breath.origin == .direct
            ? String(format: "held %.1f s", breath.width)
            : String(format: "climb %.1f s, rise %.1f s, width %.1f s, peak %.1fσ", breath.climb, breath.rise, breath.width, breath.peak)
        return "breath → \(name)  (\(detail))\(symbol.uncertain ? "  uncertain" : "")"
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

    static func suggestions(_ composer: Composer) -> String {
        composer.suggestions.enumerated().map { i, s in
            "\(i == composer.selected ? "▸ " : "")\(s.isPhrase ? "\"\(s.text)\"" : s.text) (saves \(s.breathsSaved))"
        }.joined(separator: " · ")
    }
}

/// One line per event, for logs, pipes and headless checks.
final class PlainDisplay: Display {
    private var noiseReported = false
    private var lastSuggestions = ""
    private var nextStatus = 0.0
    var status: String?

    func start(label: String) {
        print("BreathTalk · \(label)")
    }

    func show(_ output: EngineOutput, engine: BreathTalkEngine) {
        let t = Describe.time(engine.now)
        switch output {
        case .symbol(let symbol, let breath):
            print("\(t) \(Describe.symbol(symbol, breath))")
        case .decoded(let decoded):
            if let text = Describe.decoded(decoded, composer: engine.composer) { print("\(t) \(text)") }
            let suggestions = Describe.suggestions(engine.composer)
            if suggestions != lastSuggestions, !suggestions.isEmpty { print("\(t)   suggest: \(suggestions)") }
            lastSuggestions = suggestions
        case .effect(.speak(let text)):
            print("\(t) SPEAK \"\(text)\"")
        case .effect(.buzz):
            break
        case .signalChanged(let signal):
            print("\(t) source → \(signal.rawValue)")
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
        // The phone's line (live) every 10 s, so a log shows the streams' counts climbing.
        if let status, engine.now >= nextStatus {
            print("\(Describe.time(engine.now)) phone \(status)")
            nextStatus = engine.now + 10
        }
    }

    func finish(spoken: [String]) {
        print("spoken: " + (spoken.isEmpty ? "(nothing)" : spoken.map { "\"\($0)\"" }.joined(separator: ", ")))
    }
}

/// A live panel that redraws in place.
final class PanelDisplay: Display {
    private var label = ""
    private var log: [String] = []
    private var lastDraw = Date.distantPast
    var status: String?

    func start(label: String) {
        self.label = label
        Terminal.enterAltScreen()
    }

    func show(_ output: EngineOutput, engine: BreathTalkEngine) {
        switch output {
        case .symbol(let symbol, let breath): log.append(Describe.symbol(symbol, breath))
        case .decoded(let decoded): if let text = Describe.decoded(decoded, composer: engine.composer) { log.append(text) }
        case .effect(.speak(let text)): log.append("SPEAK \"\(text)\"")
        case .effect(.buzz): break
        case .signalChanged(let signal): log.append("source → \(signal.rawValue)")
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
        guard Date().timeIntervalSince(lastDraw) >= 0.1 else { return }
        draw(engine)
    }

    func finish(spoken: [String]) {
        Terminal.restore()
        print("BreathTalk · \(label)")
        print("spoken: " + (spoken.isEmpty ? "(nothing)" : spoken.map { "\"\($0)\"" }.joined(separator: ", ")))
    }

    private func draw(_ engine: BreathTalkEngine) {
        lastDraw = Date()
        let composer = engine.composer
        let detector = engine.pipeline.detector
        let now = engine.now
        let bold = "\u{1B}[1m", dim = "\u{1B}[2m", red = "\u{1B}[31m", green = "\u{1B}[32m", yellow = "\u{1B}[33m", reset = "\u{1B}[0m"
        var lines: [String] = []
        lines.append("\(bold)BreathTalk\(reset) · \(label)\(dim)   q or Ctrl-C quits\(reset)")
        if let status { lines.append("phone   \(status)") }

        if let held = engine.inhaleStartedAt {
            let seconds = now - held
            let kind = engine.config.timedClassifier.classify(.direct(start: held, end: now)).kind == .dot ? "dot" : "dash"
            lines.append(String(format: "breath  %@inhaling %.1f s%@ → %@  (dash from %.1f s)", bold, seconds, reset, kind,
                                engine.config.timedClassifier.cutoff))
        } else if engine.pipeline.quality.lastBeatTime != nil {
            let quality = engine.pipeline.quality.level(at: now)
            let color = quality == .bad ? red : quality == .fair ? yellow : green
            let source = engine.pipeline.activeSignal?.rawValue ?? "–"
            let hr = (engine.pipeline.heartRate.map { String(format: "%.0f bpm", $0) } ?? "–") + " from \(source)"
            if let sigma = detector.sigma {
                lines.append(String(format: "signal  %@%@%@ · heart rate %@ · noise σ %.1f bpm", color, quality.rawValue, reset, hr, sigma))
            } else {
                lines.append(String(format: "signal  %@settling: breathe normally %.0f/%.0f s%@ · heart rate %@", yellow,
                                    detector.settleProgress * detector.config.settleSeconds, detector.config.settleSeconds, reset, hr))
            }
            lines.append("trace   " + sparkline(detector, width: 60, colors: (red, yellow, dim, reset)))
        } else {
            let hint = label.hasPrefix("keys") ? "hold space to inhale: 1–2 s dot, 5–6 s dash"
                : label.hasPrefix("live") ? "waiting for beats: open the Bridge app, pair the band, tap Start"
                : "waiting for heartbeat data…"
            lines.append("breath  \(dim)\(hint)\(reset)")
        }

        var status = engine.isPending ? "\(yellow)breathing in…\(reset)" : "\(green)ready\(reset)"
        if let remaining = engine.decoder.letterGapRemaining(now: now) {
            status += String(format: " · letter closes in %.1f s", remaining)
        } else if let remaining = engine.decoder.wordGapRemaining(now: now), !composer.currentWord.isEmpty {
            status += String(format: " · word ends in %.1f s", remaining)
        }
        lines.append("status  " + status)
        let symbols = engine.decoder.symbols.map { "\($0.kind == .dot ? "·" : "–")\($0.uncertain ? "?" : "")" }.joined(separator: " ")
        lines.append("now     \(bold)\(symbols)\(reset)")
        lines.append("word    \(bold)\(composer.currentWord)\(reset)_")
        lines.append("said    " + composer.sentence.joined(separator: " · "))
        let suggestions = Describe.suggestions(composer)
        lines.append("next    " + (suggestions.isEmpty ? "\(dim)–\(reset)" : suggestions)
                     + "\(dim)   ..-- accept · ---. next · .-.- speak all\(reset)")
        if let phrase = composer.phraseCandidate, let remaining = engine.decoder.wordGapRemaining(now: now) {
            lines.append("phrase  \(bold)\(phrase.shortcut ?? "") → \"\(phrase.text)\"\(reset) in \(Int(remaining.rounded(.up))) s"
                         + "\(dim) (breathe again to keep spelling)\(reset)")
        } else {
            lines.append("phrase  \(dim)\(PhraseBoard.phrases.map { "\($0.shortcut) \($0.text)" }.prefix(6).joined(separator: " · ")) …\(reset)")
        }
        lines.append("")
        lines += log.reversed().map { "\(dim)\($0)\(reset)" }
        Terminal.write("\u{1B}[H" + lines.map { $0 + "\u{1B}[K" }.joined(separator: "\n") + "\u{1B}[J")
    }

    private func sparkline(_ detector: BreathEventDetector, width: Int, colors: (String, String, String, String)) -> String {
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
