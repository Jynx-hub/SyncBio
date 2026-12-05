import Foundation

/// The phrase board from the plan (§2). Breathe the shortcut, pause for the word gap, and the phrase is spoken.
/// E, T, A, I and S are never shortcuts: one breath is too easy to trigger by a sigh, A and I are real words,
/// and S is part of SOS.
public enum PhraseBoard {
    public struct Phrase: Sendable, Equatable {
        public var shortcut: String
        public var text: String

        /// The shortcut in Morse, letters split by a space (W → ".--").
        public var code: String { shortcut.compactMap { MorseTable.code(for: $0) }.joined(separator: " ") }
        /// Breaths to breathe the shortcut.
        public var breaths: Int { shortcut.compactMap { MorseTable.code(for: $0) }.reduce(0) { $0 + $1.count } }
    }

    /// The core needs first (yes, no, pain, water, help, call the nurse), the order they are shown in.
    public static let phrases: [Phrase] = [
        Phrase(shortcut: "Y", text: "Yes"),
        Phrase(shortcut: "N", text: "No"),
        Phrase(shortcut: "P", text: "I'm in pain"),
        Phrase(shortcut: "W", text: "I need water"),
        Phrase(shortcut: "H", text: "Please help me"),
        Phrase(shortcut: "C", text: "Please call the nurse"),
        Phrase(shortcut: "M", text: "Please move me"),
        Phrase(shortcut: "U", text: "I'm uncomfortable"),
        Phrase(shortcut: "R", text: "Can you repeat that?"),
        Phrase(shortcut: "B", text: "I need the bathroom"),
        Phrase(shortcut: "F", text: "Please get my family"),
        Phrase(shortcut: "L", text: "I love you"),
        Phrase(shortcut: "TY", text: "Thank you"),
    ]

    /// The wave game's order for phrases with equal use, most urgent first, so a new user's first round is
    /// Yes · No · I need water · I'm in pain. Use reorders them as it grows.
    public static let gameOrder: [String] = [
        "Yes", "No", "I need water", "I'm in pain",
        "Please help me", "Please call the nurse", "I need the bathroom", "I'm uncomfortable", "Please move me",
        "Please get my family", "Can you repeat that?", "Thank you", "I love you",
    ]

    /// Spoken twice for SOS, breathed as one run (`...---...`) or spelled S·O·S.
    public static let emergency = "I need help now"

    public static let reservedShortcuts: Set<String> = ["E", "T", "A", "I", "S"]
}
