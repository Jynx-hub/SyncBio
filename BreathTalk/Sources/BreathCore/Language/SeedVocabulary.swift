import Foundation

/// The starting vocabulary: the phrase board, core AAC words and care words.
/// `useCount` starts as a prior so the words a patient needs most rank first before any learning.
public enum SeedVocabulary {
    /// Care words, most urgent first.
    static let care: [String] = [
        "water", "pain", "help", "nurse", "bathroom", "doctor", "family", "cold", "hot", "tired",
        "sleep", "hurt", "eat", "food", "drink", "medicine", "blanket", "pillow", "sick", "dizzy",
        "scared", "breathe", "move", "turn", "sit", "lie", "up", "down", "left", "right",
        "head", "back", "chest", "leg", "arm", "stomach", "light", "phone", "mom", "dad",
    ]

    /// Core AAC words: the small set that covers most of everyday speech.
    static let core: [String] = [
        "yes", "no", "i", "you", "want", "need", "more", "stop", "go", "like",
        "not", "it", "that", "this", "what", "where", "who", "when", "how", "my",
        "me", "is", "can", "do", "get", "feel", "good", "bad", "okay", "please",
        "thank", "now", "here", "there", "again", "love", "hello", "hi", "bye", "thanks", "sorry",
    ]

    public static func entries() -> [VocabEntry] {
        var seen = Set<String>()
        var out: [VocabEntry] = []
        for phrase in PhraseBoard.phrases {
            out.append(VocabEntry(text: phrase.text, shortcut: phrase.shortcut, useCount: 3, origin: .seed, pinned: true))
            seen.insert(phrase.text.lowercased())
        }
        for (rank, word) in care.enumerated() where seen.insert(word).inserted {
            out.append(VocabEntry(text: word, useCount: rank < 10 ? 3 : 2, origin: .seed))
        }
        for word in core where seen.insert(word).inserted {
            out.append(VocabEntry(text: word, useCount: 2, origin: .seed))
        }
        return out
    }
}
