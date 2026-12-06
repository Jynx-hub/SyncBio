import Foundation

/// Context ranking: sentences said before, the caregiver's question, and where in the sentence we are. Every bonus is
/// zero for `RankingContext.none`, so the plain ranking is unchanged.
extension Vocabulary {
    /// Scores `context` against entries; built once per ranking so saved sentences are scanned once.
    struct ContextScorer {
        let context: RankingContext
        let heard: HeardQuestion?
        /// The rest of every saved sentence that starts with the sentence so far, and how often it was said.
        let rests: [(words: [String], count: Int)]
        let morse: Bool

        /// How often sentences said before went on with `words` from here.
        func saidNext(_ words: [String]) -> Int {
            rests.reduce(0) { $0 + ($1.words.starts(with: words) ? $1.count : 0) }
        }

        /// Extra score for `entry`. `morse` adds the mid-sentence phrase penalty: once a sentence has started a phrase's
        /// shortcut can't fire (its shortcut tier, up to +100, means nothing) and a phrase rarely continues a sentence,
        /// so words should lead there.
        func bonus(_ entry: VocabEntry) -> Double {
            guard !context.isNone, let first = entry.words.first else { return 0 }
            var bonus = 0.0
            let said = saidNext(entry.words)
            if said > 0 {
                // Mid-sentence the saved sentences are specific. At the start many begin the same way ("I …"), so
                // it is a nudge that leaves the board phrases on the first page.
                bonus += context.sentence.isEmpty ? 2 + 3 * log2(1 + Double(said)) : 35 + 8 * log2(1 + Double(said))
            }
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

        /// A learned word said only once is normally hidden (it may be a typo). It shows when the context points right
        /// at it: it came next in a sentence said before, or the caregiver offered it.
        func revives(_ entry: VocabEntry) -> Bool {
            guard !context.isNone, !entry.isPhrase, let first = entry.words.first else { return false }
            return saidNext([first]) > 0 || (heard?.alternativeWords.contains(first) ?? false)
        }
    }

    func contextScorer(_ context: RankingContext, now: Date, morse: Bool = false) -> ContextScorer {
        ContextScorer(context: context, heard: context.heard.flatMap { $0.isFresh(now: now) ? $0 : nil },
                      rests: context.history ? sentenceRests(after: context.sentence) : [], morse: morse)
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

    /// The rest of every saved sentence that starts with `sentence` (empty: every saved sentence), uppercased words.
    func sentenceRests(after sentence: [String]) -> [(words: [String], count: Int)] {
        let said = sentence.map { Self.letters($0) }.filter { !$0.isEmpty }
        return data.sentenceCounts.compactMap { key, count in
            let words = key.split(separator: " ").map { Self.letters($0) }.filter { !$0.isEmpty }
            guard words.count > said.count, words.starts(with: said) else { return nil }
            return (Array(words.dropFirst(said.count)), count)
        }
    }
}
