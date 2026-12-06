import Foundation

/// How the terminal panel words and draws the cross-off game: the B/H (or I/E) codes, the beat and its countdown, the
/// options still alive and the ones crossed off, the reading state and the start prompt. Plain strings (with optional
/// colour codes), so the panel and the tests share it.
public enum CrossOffScreen {
    public struct Style: Sendable {
        public var bold = "", dim = "", green = "", yellow = "", red = "", strike = "", reset = ""
        public init() {}
        public init(bold: String, dim: String, green: String, yellow: String, red: String, strike: String, reset: String) {
            self.bold = bold; self.dim = dim; self.green = green; self.yellow = yellow; self.red = red; self.strike = strike
            self.reset = reset
        }
        /// No colour at all (tests).
        public static let plain = Style()
        /// ANSI colours for the terminal.
        public static let ansi = Style(bold: "\u{1B}[1m", dim: "\u{1B}[2m", green: "\u{1B}[32m", yellow: "\u{1B}[33m",
                                       red: "\u{1B}[31m", strike: "\u{1B}[9m", reset: "\u{1B}[0m")
    }

    /// Words for the symbols, for the help line.
    private static func names(_ inhaleExhale: Bool) -> (yes: String, no: String) {
        inhaleExhale ? ("I (inhale)", "E (exhale)") : ("B (breath)", "H (hold)")
    }

    /// What to do, as one line. `keys` is the spacebar on a laptop; otherwise the band.
    public static func help(keys: Bool, inhaleExhale: Bool) -> String {
        if inhaleExhale {
            return keys ? "EXPERIMENTAL · tap space = I (inhale), hold space a long time = E (exhale) · Enter starts"
                : "EXPERIMENTAL · each beat reads inhale (I) or exhale (E) from heart rate · a flat beat repeats"
        }
        return keys
            ? "each beat: hold space (any length) = B (breath), do nothing = H (hold) · hold ~9 s = undo a beat · Enter starts · q quits"
            : "each beat: take a breath = B, breathe normally and stay still = H · Enter starts · q quits"
    }

    /// The live line above the options: why nothing counts yet, or the beat, its countdown and what's being read.
    public static func status(_ engine: BreathTalkEngine, style s: Style = .plain) -> String {
        let game = engine.game
        if engine.isHolding { return "\(s.red)weak signal\(s.reset) · the beats wait until the signal is back" }
        if engine.isSettling { return "\(s.yellow)settling\(s.reset) · the beats wait until breaths can be found" }
        guard game.started, let round = game.crossOff else {
            return "\(s.yellow)not started\(s.reset) · press \(s.bold)Enter\(s.reset) (Go) or take one deep breath to start"
        }
        if let preview = game.previewed, game.choices.indices.contains(preview) {
            return "reply \(s.bold)\"\(game.choices[preview].text)\"\(s.reset) · next beat: B says it, H cancels"
        }
        let now = engine.now
        let total = game.choices.first?.pattern.count ?? 0
        let beat = (game.currentBeat ?? 0) + 1
        let symbols = names(round.inhaleExhale)
        var text = "beat \(s.bold)\(min(beat, max(total, 1)))/\(total)\(s.reset) · \(symbols.yes) or \(symbols.no)"
        if let remaining = game.beatRemaining(now: now) { text += " · \(Int(remaining.rounded(.up))) s left" }
        if engine.crossOffReading != nil {
            text += " · \(s.yellow)reading…\(s.reset) a breath now counts as \(symbols.yes.prefix(1))"
        } else if engine.isRelaxing {
            text += " · counted, relax the exhale"
        }
        return text
    }

    /// A bar for the beat: filled as the window runs out, so the pulse is visible. `width` cells.
    public static func beatBar(_ engine: BreathTalkEngine, width: Int = 20, style s: Style = .plain) -> String? {
        guard let fraction = engine.game.beatFraction(now: engine.now) else { return nil }
        let filled = min(width, max(0, Int((fraction * Double(width)).rounded())))
        let reading = engine.crossOffReading != nil
        let color = reading ? s.yellow : s.green
        return "beat    \(color)\(String(repeating: "█", count: filled))\(s.dim)\(String(repeating: "░", count: width - filled))\(s.reset)"
    }

    /// What has counted so far this round: "B · _" (a blank per beat still to come).
    public static func inputLine(_ engine: BreathTalkEngine, style s: Style = .plain) -> String? {
        guard let round = engine.game.crossOff, let total = engine.game.choices.first?.pattern.count else { return nil }
        var cells = round.input.prefix(total).map { "\(s.bold)\($0.rawValue)\(s.reset)" }
        cells += Array(repeating: "\(s.dim)_\(s.reset)", count: max(0, total - cells.count))
        return "input   " + cells.joined(separator: " · ")
    }

    /// One line per option: its code (beats already matched in colour, the next one marked), the text, and `✗` with a
    /// strike-through once crossed off. While a breath forms, the options a B would keep carry the reading mark.
    public static func rows(_ engine: BreathTalkEngine, style s: Style = .plain) -> [String] {
        let game = engine.game
        guard !game.choices.isEmpty else { return ["        \(s.dim)dealing options…\(s.reset)"] }
        let inhaleExhale = game.config.inhaleExhale
        let alive = Set(game.remaining)
        let reading = engine.crossOffReading ?? []
        let done = game.crossOff?.input.count ?? 0
        let wordWidth = game.choices.map(\.text.count).max() ?? 0
        return game.choices.indices.map { i in
            let choice = game.choices[i]
            let symbols = choice.pattern.map { BeatSymbol.symbol(for: $0, inhaleExhale: inhaleExhale).rawValue }
            let word = choice.text.padding(toLength: wordWidth, withPad: " ", startingAt: 0)
            guard alive.contains(i) else {
                return "      \(s.red)✗\(s.reset) \(s.dim)\(s.strike)\(word)  \(symbols.joined(separator: "·"))\(s.reset)  \(s.dim)crossed off\(s.reset)"
            }
            let code = symbols.enumerated().map { beat, symbol in
                beat < done ? "\(s.green)\(symbol)\(s.reset)"
                    : beat == done ? "\(s.yellow)\(s.bold)\(symbol)\(s.reset)" : "\(s.dim)\(symbol)\(s.reset)"
            }.joined(separator: "·")
            let mark = reading.contains(i) ? "  \(s.yellow)◀ reading…\(s.reset)" : ""
            return "      \(s.green)●\(s.reset) \(s.bold)\(word)\(s.reset)  \(code)\(mark)"
        }
    }

    /// The whole game block for the panel: the countdown bar, input so far, the options, and the help line.
    public static func lines(_ engine: BreathTalkEngine, keys: Bool, style s: Style = .plain) -> [String] {
        var out = ["status  " + status(engine, style: s)]
        if let bar = beatBar(engine, style: s) { out.append(bar) }
        if let input = inputLine(engine, style: s) { out.append(input) }
        out.append("")
        out += rows(engine, style: s)
        out.append("")
        out.append("said    " + engine.composer.sentence.joined(separator: " · "))
        out.append("\(s.dim)\(help(keys: keys, inhaleExhale: engine.game.config.inhaleExhale))\(s.reset)")
        return out
    }

    // MARK: Plain / log wording

    /// The start line: how many beats, how long, and what to do.
    public static func startedLine(_ game: WaveGame) -> String {
        let beats = game.choices.first?.pattern.count ?? game.config.breathsPerWord
        let symbols = names(game.config.inhaleExhale)
        return String(format: "started: %d beats of %.1f s a word · each beat, %@ or %@ · options crossed off as you go",
                      beats, game.timing.beatSeconds, symbols.yes, symbols.no)
    }

    /// The line for a beat's symbol fed to the reply server.
    public static func replyBreathLine(_ symbol: Symbol, inhaleExhale: Bool) -> String {
        "\(BeatSymbol.symbol(for: symbol.kind, inhaleExhale: inhaleExhale).rawValue) beat → reply server"
    }

    /// A detected or pressed breath. It counts for the beat it began in (the beat line says B or H), so this line
    /// doesn't classify it, except for a pressed key in the experimental mode (short = I, long = E).
    public static func breathLine(_ symbol: Symbol, inhaleExhale: Bool, direct: Bool, detail: String) -> String {
        if inhaleExhale, direct {
            return "breath → \(BeatSymbol.symbol(for: symbol.kind, inhaleExhale: true).rawValue)  (\(detail))"
        }
        return "breath → counted for its beat  (\(detail))"
    }

    /// "beat 1: B (1 breath) → 2 left · crossed off: Help, Water" (the same wording as the plain log).
    public static func verdictLine(_ verdict: CrossOffVerdict) -> String {
        if verdict.symbol == .neutral { return "beat \(verdict.beat + 1): N (no clear inhale or exhale) → beat repeats" }
        let count = verdict.breaths > 0 ? " (\(verdict.breaths) breath\(verdict.breaths == 1 ? "" : "s"))" : ""
        let crossed = verdict.crossedOff.isEmpty ? "" : " · crossed off: " + verdict.crossedOff.joined(separator: ", ")
        return "beat \(verdict.beat + 1): \(verdict.symbol.rawValue)\(count) → \(verdict.left) left\(crossed)"
    }
}

extension BreathTalkEngine {
    /// True while the wave game runs in cross-off select mode (the screens draw beats, not hills).
    public var isCrossOffGame: Bool { config.mode == .game && config.game.select == .crossoff }
}
