import Foundation

/// Context ranking: sentences said before, the caregiver's question, and where in the sentence we are. Every bonus is
/// zero for `RankingContext.none`, so the plain ranking is unchanged.
extension Vocabulary {
    /// Scores `context` against entries; built once per ranking so saved sentences are scanned once.
    struct ContextScorer {
        let context: RankingContext
        let heard: HeardQuestion?
        let continuations: [String: Int]
        let morse: Bool

        /// Extra score for `entry`. `morse` adds the mid-sentence phrase penalty: once a sentence has started a phrase's
        /// shortcut can't fire (its shortcut tier, up to +100, means nothing) and a phrase rarely continues a sentence,
        /// so words should lead there.
        func bonus(_ entry: VocabEntry) -> Double {
            guard !context.isEmpty, let first = entry.words.first else { return 0 }
            var bonus = 0.0
            if let said = continuations[first] { bonus += 35 + 8 * log2(1 + Double(said)) }
            if let heard {
                if heard.alternativeWords.contains(first) {
                    bonus += 45
                } else if heard.contentWords.contains(first) {
                    bonus += 20
                }
                if heard.isYesNo, context.sentence.isEmpty, ["YES", "NO"].contains(entry.words.joined(separator: " ")) {
                    bonus += 40
                }
            }
            if morse, !context.sentence.isEmpty, entry.isPhrase { bonus -= 80 }
            return bonus
        }
    }

    func contextScorer(_ context: RankingContext, now: Date, morse: Bool = false) -> ContextScorer {
        ContextScorer(context: context, heard: context.heard.flatMap { $0.isFresh(now: now) ? $0 : nil },
                      continuations: continuationCounts(context.sentence), morse: morse)
    }

    /// Offered options the vocabulary doesn't have ("juice"), as temporary entries for this question only. They are
    /// never saved; saying one learns it the usual way.
    func heardCandidates(_ context: RankingContext, now: Date) -> [VocabEntry] {
        guard let heard = context.heard, heard.isFresh(now: now) else { return [] }
        var known = Set(data.entries.map { $0.text.lowercased() })
        return heard.alternatives.compactMap { option in
            guard !Self.letters(option).isEmpty, known.insert(option).inserted else { return nil }
            return VocabEntry(text: option, origin: .user)
        }
    }

    /// For the sentence so far, the next word (uppercased) of every saved sentence that starts with it, and how many
    /// times the most-said such sentence was said.
    func continuationCounts(_ sentence: [String]) -> [String: Int] {
        let said = sentence.map { Self.letters($0) }.filter { !$0.isEmpty }
        guard !said.isEmpty else { return [:] }
        var next: [String: Int] = [:]
        for (key, count) in data.sentenceCounts {
            let words = key.split(separator: " ").map { Self.letters($0) }.filter { !$0.isEmpty }
            guard words.count > said.count, words.starts(with: said) else { continue }
            next[words[said.count]] = max(next[words[said.count]] ?? 0, count)
        }
        return next
    }
}
