import Foundation

/// Breath commands, resolved at the letter gap like letters. None of these codes is an English letter.
public enum Command: String, Sendable, CaseIterable, Equatable {
    /// Take the highlighted suggestion (or finish the word as typed).
    case accept = "..--"
    /// Highlight the next suggestion.
    case next = "---."
    /// Say the whole sentence again, then start a new one.
    case speak = ".-.-"
    /// Take back the last letter of the word, or else the last word said (four long breaths).
    case undo = "----"

    public var code: String { rawValue }
    public var breaths: Int { rawValue.count }
}

public enum MorseTable {
    public static let codes: [Character: String] = [
        "A": ".-", "B": "-...", "C": "-.-.", "D": "-..", "E": ".", "F": "..-.", "G": "--.", "H": "....",
        "I": "..", "J": ".---", "K": "-.-", "L": ".-..", "M": "--", "N": "-.", "O": "---", "P": ".--.",
        "Q": "--.-", "R": ".-.", "S": "...", "T": "-", "U": "..-", "V": "...-", "W": ".--", "X": "-..-",
        "Y": "-.--", "Z": "--..",
        "0": "-----", "1": ".----", "2": "..---", "3": "...--", "4": "....-",
        "5": ".....", "6": "-....", "7": "--...", "8": "---..", "9": "----.",
    ]

    public static let letters: [String: Character] = Dictionary(uniqueKeysWithValues: codes.map { ($1, $0) })

    /// SOS sent as one run of nine breaths.
    public static let sos = "...---..."

    public static func code(for character: Character) -> String? {
        codes[Character(character.uppercased())]
    }

    /// Breaths needed to spell `text` (letters and digits only; spaces are pauses and cost nothing).
    public static func breaths(_ text: String) -> Int {
        text.reduce(0) { $0 + (code(for: $1)?.count ?? 0) }
    }

    /// `text` as Morse, letters separated by spaces and words by " / ".
    public static func encode(_ text: String) -> String {
        text.uppercased().split(separator: " ").map { word in
            word.compactMap { code(for: $0) }.joined(separator: " ")
        }.joined(separator: " / ")
    }
}
