import BreathCore

/// The wave game's lines in the terminal: one row per word choice, each breath a hill (narrow = short, wide = long),
/// with the ball on every line that still matches.
enum WaveRows {
    private static let lead = 2
    private static let gap = 2
    private static let baseline: Character = "▁"

    private static func hill(_ kind: SymbolKind) -> [Character] {
        kind == .dot ? Array("▃▆▃") : Array("▂▄▆██▆▄▂")
    }

    /// The row's cells, and where each breath's hill starts and how wide it is.
    static func line(_ pattern: [SymbolKind]) -> (cells: [Character], hills: [(start: Int, width: Int)]) {
        var cells = [Character](repeating: baseline, count: lead)
        var hills: [(start: Int, width: Int)] = []
        for kind in pattern {
            let shape = hill(kind)
            hills.append((cells.count, shape.count))
            cells += shape
            cells += [Character](repeating: baseline, count: gap)
        }
        return (cells, hills)
    }

    /// The ball's column on a line: just before the hill it's on while resting, partway up while a breath forms
    /// (by how long the breath has lasted against a typical short or long one), at the end once every breath counted.
    static func ballColumn(_ ball: WaveGame.Ball, on line: (cells: [Character], hills: [(start: Int, width: Int)]),
                           pattern: [SymbolKind]) -> Int {
        guard ball.segment < line.hills.count else { return line.cells.count - 1 }
        let hill = line.hills[ball.segment]
        guard let forming = ball.forming else { return hill.start - 1 }
        let typical = pattern[ball.segment] == .dot ? 2.5 : 6.0
        let progress = min(1, max(0, forming / typical))
        return hill.start + Int((progress * Double(hill.width - 1)).rounded())
    }

    static func rows(_ engine: BreathTalkEngine, style: (bold: String, dim: String, green: String, yellow: String, reset: String)) -> [String] {
        let game = engine.game
        guard !game.choices.isEmpty else { return ["        \(style.dim)dealing words…\(style.reset)"] }
        if game.isConfirmScan, let lit = game.scanLit {
            // Scan mode, the ball reached a reply: Say it or Back.
            let reply = game.previewed.map { game.choices[$0].text } ?? ""
            return ["      \(style.dim)reply\(style.reset)  \(style.bold)\(reply)\(style.reset)"]
                + ScanCursor.confirmLabels.enumerated().map { i, label in
                    i == lit ? "      \(style.yellow)▶ \(style.bold)\(label)\(style.reset)" : "        \(style.dim)\(label)\(style.reset)"
                }
        }
        let remaining = Set(game.remaining)
        let ball = engine.ball
        let lines = game.choices.map { line($0.pattern) }
        let width = lines.map(\.cells.count).max() ?? 0
        let wordWidth = game.choices.map(\.text.count).max() ?? 0
        return game.choices.indices.map { i in
            let choice = game.choices[i]
            var cells = lines[i].cells + [Character](repeating: baseline, count: width - lines[i].cells.count)
            let live = remaining.contains(i)
            var ballAt: Int?
            if live {
                ballAt = ballColumn(ball, on: lines[i], pattern: choice.pattern)
                // Leaning the other way while a key is held: this line is about to drop out.
                if let leaning = ball.leaning, ball.segment < choice.pattern.count, choice.pattern[ball.segment] != leaning {
                    ballAt = nil
                }
            }
            if let at = ballAt { cells[at] = "●" }
            let color = live ? style.green : style.dim
            let wave = cells.map { $0 == "●" ? "\(style.reset)\(style.bold)●\(style.reset)\(color)" : String($0) }.joined()
            let marker = i == game.scanLit ? "\(style.yellow)▶\(style.reset) "
                : i == game.target ? "\(style.yellow)▸\(style.reset) " : "  "
            let word = choice.text.padding(toLength: wordWidth, withPad: " ", startingAt: 0)
            let label = live ? "\(style.bold)\(word)\(style.reset)" : "\(style.dim)\(word)\(style.reset)"
            return "      \(marker)\(color)\(wave)\(style.reset)  \(label)  \(style.dim)\(Describe.pattern(choice.pattern))\(style.reset)"
        }
    }
}
