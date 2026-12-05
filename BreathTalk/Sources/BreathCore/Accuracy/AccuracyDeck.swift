import Foundation

/// One prompted test symbol: a single dot, a single dash, or a two-breath letter.
public struct AccuracyTarget: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case dot, dash, letter
    }

    /// Morse code, dots and dashes.
    public var code: String
    /// The letter the code spells ("E" for a lone dot, "T" for a lone dash).
    public var letter: String

    public init(code: String, letter: String) {
        self.code = code
        self.letter = letter
    }

    public init?(letter: Character) {
        guard let code = MorseTable.code(for: letter) else { return nil }
        self.init(code: code, letter: String(letter).uppercased())
    }

    public var kind: Kind { code == "." ? .dot : code == "-" ? .dash : .letter }

    public var symbols: [SymbolKind] { code.compactMap(SymbolKind.init(rawValue:)) }

    /// How results name it: "dot", "dash", or the letter.
    public var label: String { Self.name(letter: letter) }

    /// "dot" for E, "dash" for T, the letter otherwise: a lone breath reads as what it is.
    public static func name(letter: String) -> String {
        letter == "E" ? "dot" : letter == "T" ? "dash" : letter
    }

    /// A code drawn with the panel's symbols: "· –".
    public static func draw(_ code: String) -> String {
        code.map { $0 == "." ? "·" : $0 == "-" ? "–" : String($0) }.joined(separator: " ")
    }
}

/// The targets an accuracy run prompts, shuffled from a seed so a run can be repeated.
public enum AccuracyDeck {
    /// The two-breath letters. N and M are also phrase-board shortcuts ("No", "Please move me").
    public static let letters: [Character] = ["I", "A", "N", "M"]

    /// `count` targets: about 35% lone dots, 35% lone dashes, the rest two-breath letters, each letter at least once
    /// when there's room, and never more than 2 identical targets in a row.
    public static func make(count: Int, seed: UInt64) -> [AccuracyTarget] {
        let count = max(1, count)
        var rng = SeededRandom(seed: seed)
        let dots = Int((Double(count) * 0.35).rounded())
        let dashes = Int((Double(count) * 0.35).rounded())
        let pairs = max(0, count - dots - dashes)
        var deck = [AccuracyTarget](repeating: AccuracyTarget(letter: "E")!, count: dots)
            + [AccuracyTarget](repeating: AccuracyTarget(letter: "T")!, count: dashes)
        var pool: [Character] = []
        while pool.count < pairs { pool += letters.shuffled(using: &rng) }
        deck += pool.prefix(pairs).compactMap(AccuracyTarget.init(letter:))
        return order(deck, using: &rng)
    }

    /// A random order with no target three times running: each next target is drawn from those that don't extend a
    /// run of two, weighted by how many of each are left (which keeps the end of the deck from being all one kind).
    static func order(_ deck: [AccuracyTarget], using rng: inout SeededRandom) -> [AccuracyTarget] {
        var left = deck
        var out: [AccuracyTarget] = []
        while !left.isEmpty {
            let blocked = out.count >= 2 && out[out.count - 1] == out[out.count - 2] ? out.last : nil
            var choices = left.indices.filter { left[$0] != blocked }
            if choices.isEmpty { choices = Array(left.indices) }
            let pick = choices[Int.random(in: 0..<choices.count, using: &rng)]
            out.append(left.remove(at: pick))
        }
        return out
    }

    /// The deck as a simulator script: one raw code per target, `[.][-.][..]`.
    public static func script(for deck: [AccuracyTarget]) -> String {
        deck.map { "[\($0.code)]" }.joined()
    }

    static func hasLongRun(_ deck: [AccuracyTarget]) -> Bool {
        deck.indices.dropFirst(2).contains { deck[$0] == deck[$0 - 1] && deck[$0] == deck[$0 - 2] }
    }
}
