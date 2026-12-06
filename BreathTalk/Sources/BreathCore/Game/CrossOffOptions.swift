import Foundation

/// Where the cross-off game's options come from: suggested replies first (the phone's Conversation cards), then a fixed
/// list that always works, with no Mac and no cards.
public enum CrossOffOptions {
    /// The smallest breath (peak, in σ of the resting noise) that counts in cross-off on the band: a normal breath
    /// reads as a hold, a big deliberate one as B. See `BreathTalkEngine.Config.crossOffMinPeak`.
    public static let defaultMinPeak = 6.0

    /// The fixed list. Help is kept off the all-hold code (4th of 4), so sitting still never calls for help.
    public static let fallback = ["Yes", "No", "Help", "Water", "Thank you", "Pain", "Bathroom", "I love you"]

    /// Suggestions first, then the fixed list, duplicates (ignoring case and spaces) and blanks removed. Pages of the
    /// game are slices of it, so the first `choiceCount` show first.
    public static func make(suggested: [String]) -> [VocabEntry] {
        var seen = Set<String>()
        var out: [VocabEntry] = []
        for text in suggested + fallback {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            guard !trimmed.isEmpty, seen.insert(key).inserted else { continue }
            out.append(VocabEntry(text: trimmed))
        }
        return out
    }
}
