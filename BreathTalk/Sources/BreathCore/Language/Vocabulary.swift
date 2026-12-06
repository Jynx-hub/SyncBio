import Foundation

/// A word or phrase the user can say. Plan §4.
public struct VocabEntry: Codable, Sendable, Equatable {
    public enum Origin: String, Codable, Sendable { case seed, user, learned }

    public var text: String
    public var shortcut: String?
    public var useCount: Int
    public var lastUsed: Date?
    public var origin: Origin
    public var pinned: Bool

    public init(text: String, shortcut: String? = nil, useCount: Int = 0, lastUsed: Date? = nil,
                origin: Origin = .user, pinned: Bool = false) {
        self.text = text
        self.shortcut = shortcut
        self.useCount = useCount
        self.lastUsed = lastUsed
        self.origin = origin
        self.pinned = pinned
    }

    public var isPhrase: Bool { words.count > 1 }

    /// Uppercased words with punctuation stripped, for matching.
    public var words: [String] {
        text.split(separator: " ").map { Vocabulary.letters($0) }.filter { !$0.isEmpty }
    }

    /// First letters of each word: "I need water" → "INW".
    public var initials: String { String(words.compactMap(\.first)) }
}

/// One suggestion, with how many breaths taking it saves over spelling the rest.
public struct Suggestion: Sendable, Equatable {
    public enum Match: Int, Sendable, Comparable {
        case shortcut = 0, shortcutPrefix, initials, firstWord, anyWord, nextWord
        public static func < (a: Match, b: Match) -> Bool { a.rawValue < b.rawValue }
    }

    public var text: String
    public var isPhrase: Bool
    public var breathsSaved: Int
    public var match: Match
}

/// Everything that persists: entries, word pairs, and how often each sentence was spoken.
public struct VocabularyData: Codable, Sendable, Equatable {
    public var version = 1
    public var entries: [VocabEntry]
    /// previous word → next word → count, all lowercased.
    public var bigrams: [String: [String: Int]] = [:]
    public var sentenceCounts: [String: Int] = [:]

    public init(entries: [VocabEntry]) {
        self.entries = entries
    }

    public static func seed() -> VocabularyData { VocabularyData(entries: SeedVocabulary.entries()) }

    /// Makes every board shortcut work in a vocabulary saved before it joined the board. A missing phrase is added as
    /// the seed list has it; one already learned (said twice, with an initials shortcut) gets the board's shortcut.
    /// A shortcut already in use, or a phrase the user wrote, is left alone, so the user's own entries always win.
    public func addingMissingBoardPhrases() -> VocabularyData {
        var data = self
        for phrase in PhraseBoard.phrases where !data.entries.contains(where: { $0.shortcut == phrase.shortcut }) {
            if let i = data.entries.firstIndex(where: { $0.text.lowercased() == phrase.text.lowercased() }) {
                guard data.entries[i].origin != .user else { continue }
                data.entries[i].shortcut = phrase.shortcut
                data.entries[i].pinned = true
            } else {
                data.entries.append(VocabEntry(text: phrase.text, shortcut: phrase.shortcut, useCount: 3, origin: .seed, pinned: true))
            }
        }
        return data
    }
}

/// Matches what has been breathed so far against the vocabulary, ranks by usefulness, and learns from what gets spoken.
public struct Vocabulary: Sendable {
    /// ACCEPT is four breaths, so a suggestion has to save more than that to be worth showing.
    public static let acceptCost = Command.accept.breaths
    /// A learned word appears only after this many uses, so a typo isn't learned.
    public static let learnedMinimumUses = 2

    public private(set) var data: VocabularyData

    public init(data: VocabularyData = .seed()) {
        self.data = data
    }

    public var entries: [VocabEntry] { data.entries }

    public static func letters<S: StringProtocol>(_ text: S) -> String {
        String(text.uppercased().filter { $0.isLetter || $0.isNumber })
    }

    /// The phrase whose shortcut is exactly `code`.
    public func phrase(forShortcut code: String) -> VocabEntry? {
        guard !code.isEmpty else { return nil }
        return data.entries.first { $0.shortcut == code && $0.isPhrase }
            ?? data.entries.first { $0.shortcut == code }
    }

    /// True when some word, phrase or shortcut starts with these letters.
    public func continues(_ rawPrefix: String) -> Bool {
        let prefix = Self.letters(rawPrefix)
        guard !prefix.isEmpty else { return true }
        return data.entries.contains { entry in
            isVisible(entry) && ((entry.shortcut?.hasPrefix(prefix) ?? false) || (entry.words.first?.hasPrefix(prefix) ?? false))
        }
    }

    /// Suggestions for the letters typed so far in the current word, best first.
    /// `context` adds sentences said before, the caregiver's question and sentence position (`Vocabulary+Context`).
    public func suggestions(prefix rawPrefix: String, previousWord: String?, limit: Int = 3, now: Date = Date(),
                            context: RankingContext = .none) -> [Suggestion] {
        let prefix = Self.letters(rawPrefix)
        guard !prefix.isEmpty else { return [] }
        let prefixCost = MorseTable.breaths(prefix)
        let scorer = contextScorer(context, now: now, morse: true)
        var scored: [(Suggestion, Double)] = []
        for entry in data.entries.filter({ isVisible($0) || scorer.revives($0) }) + heardCandidates(context, now: now) {
            guard let match = match(entry, prefix: prefix) else { continue }
            let saved = MorseTable.breaths(entry.text) - prefixCost - Self.acceptCost
            guard saved > 0 else { continue }
            let suggestion = Suggestion(text: entry.text, isPhrase: entry.isPhrase, breathsSaved: saved, match: match)
            scored.append((suggestion, score(entry, match: match, previousWord: previousWord, now: now) + scorer.bonus(entry)))
        }
        return ranked(scored, limit: limit)
    }

    /// Likely next words after `previousWord`, from word pairs the user has said.
    /// With a `context`, the next words of sentences said before join in and lead.
    public func nextWords(after previousWord: String, limit: Int = 3, now: Date = Date(),
                          context: RankingContext = .none) -> [Suggestion] {
        var followers = data.bigrams[previousWord.lowercased()] ?? [:]
        let scorer = contextScorer(context, now: now)
        if !context.sentence.isEmpty {
            for rest in scorer.rests where followers[rest.words[0].lowercased()] == nil { followers[rest.words[0].lowercased()] = 0 }
        }
        guard !followers.isEmpty else { return [] }
        let scored: [(Suggestion, Double)] = followers.compactMap { word, count in
            guard let entry = data.entries.first(where: { !$0.isPhrase && $0.text.lowercased() == word }),
                  isVisible(entry) || scorer.revives(entry) else { return nil }
            let saved = MorseTable.breaths(word) - Self.acceptCost
            guard saved > 0 else { return nil }
            return (Suggestion(text: entry.text, isPhrase: false, breathsSaved: saved, match: .nextWord),
                    Double(count) + scorer.bonus(entry))
        }
        return ranked(scored, limit: limit)
    }

    /// Every word and phrase for the wave game, best first, for what's been said so far. At the start of a sentence
    /// phrases and board entries lead (most urgent first while uses are equal); after a word, the words said after it
    /// before lead, then other words. No "breaths saved" filter: every choice costs the same few breaths.
    /// `context` adds sentences said before and the caregiver's question (`Vocabulary+Context`); offered options the
    /// vocabulary lacks join for that question.
    public func choices(after previousWord: String?, excluding: Set<String> = [], now: Date = Date(),
                        context: RankingContext = .none) -> [VocabEntry] {
        let previous = previousWord?.lowercased()
        let followers = previous.flatMap { data.bigrams[$0] } ?? [:]
        let urgency = Dictionary(PhraseBoard.gameOrder.enumerated().map { ($1.lowercased(), $0) }, uniquingKeysWith: min)
        let scorer = contextScorer(context, now: now)
        var scored: [(entry: VocabEntry, score: Double, order: Int)] = []
        for (index, entry) in (data.entries + heardCandidates(context, now: now)).enumerated()
            where isVisible(entry) || scorer.revives(entry) {
            let key = entry.text.lowercased()
            guard !excluding.contains(key) else { continue }
            var s = 8 * log2(1 + Double(entry.useCount))
            if let last = entry.lastUsed, now.timeIntervalSince(last) < 86_400 { s += 5 }
            // Phrases and board entries ("Yes", "No") start sentences; mid-sentence they make way for words.
            let starter = entry.isPhrase || entry.shortcut != nil
            if previous == nil {
                if entry.pinned { s += 10 }
            } else {
                if let pairs = entry.words.first.flatMap({ followers[$0.lowercased()] }) { s += 30 + 6 * log2(1 + Double(pairs)) }
                if starter { s -= 20 }
            }
            s += scorer.bonus(entry)
            let order = previous == nil ? urgency[key] ?? PhraseBoard.gameOrder.count + index : index
            scored.append((entry, s, order))
        }
        var seen = Set<String>()
        return scored
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }
            .map(\.entry)
            .filter { seen.insert($0.text.lowercased()).inserted }
    }

    // MARK: Learning

    /// Counts a spoken word, adding it as learned when it's new, and records the word pair.
    public mutating func learnWord(_ word: String, previous: String?, now: Date = Date()) {
        let key = word.lowercased()
        guard !Self.letters(key).isEmpty else { return }
        if let i = data.entries.firstIndex(where: { !$0.isPhrase && $0.text.lowercased() == key }) {
            data.entries[i].useCount += 1
            data.entries[i].lastUsed = now
        } else {
            data.entries.append(VocabEntry(text: key, useCount: 1, lastUsed: now, origin: .learned))
        }
        if let previous {
            data.bigrams[previous.lowercased(), default: [:]][key, default: 0] += 1
        }
    }

    public mutating func learnPhraseUse(_ text: String, now: Date = Date()) {
        guard let i = data.entries.firstIndex(where: { $0.text == text }) else { return }
        data.entries[i].useCount += 1
        data.entries[i].lastUsed = now
    }

    /// Counts a finished sentence. The second time the same sentence is said, it becomes a phrase whose shortcut is
    /// its initials (when those are free).
    public mutating func learnSentence(_ words: [String], now: Date = Date()) {
        guard words.count >= 2 else { return }
        let text = words.joined(separator: " ")
        let key = text.lowercased()
        let count = (data.sentenceCounts[key] ?? 0) + 1
        data.sentenceCounts[key] = count
        guard count >= 2, !data.entries.contains(where: { $0.text.lowercased() == key }) else { return }
        var entry = VocabEntry(text: text, useCount: count, lastUsed: now, origin: .learned)
        let initials = entry.initials
        // Initials that spell a word ("go out" → GO) would hijack that word at the start of a sentence.
        let spellsAWord = data.entries.contains { $0.words.first == initials }
        if initials.count >= 2, !spellsAWord, !PhraseBoard.reservedShortcuts.contains(initials),
           !data.entries.contains(where: { $0.shortcut == initials }) {
            entry.shortcut = initials
        }
        data.entries.append(entry)
    }

    // MARK: Ranking

    private func isVisible(_ entry: VocabEntry) -> Bool {
        entry.origin != .learned || entry.useCount >= Self.learnedMinimumUses
    }

    /// Plan §4 tiers: exact shortcut, shortcut prefix, phrase initials, first-word prefix, any-word prefix.
    private func match(_ entry: VocabEntry, prefix: String) -> Suggestion.Match? {
        if let shortcut = entry.shortcut {
            if shortcut == prefix { return .shortcut }
            if shortcut.hasPrefix(prefix) { return .shortcutPrefix }
        }
        let words = entry.words
        guard let first = words.first else { return nil }
        if entry.isPhrase, prefix.count >= 2, entry.initials.hasPrefix(prefix) { return .initials }
        if first.hasPrefix(prefix), first != prefix || entry.isPhrase { return .firstWord }
        if entry.isPhrase, words.dropFirst().contains(where: { $0.hasPrefix(prefix) }) { return .anyWord }
        return nil
    }

    private func score(_ entry: VocabEntry, match: Suggestion.Match, previousWord: String?, now: Date) -> Double {
        let tier: Double = switch match {
        case .shortcut: 100
        case .shortcutPrefix: 60
        case .initials: 50
        case .firstWord: 40
        case .anyWord: 20
        case .nextWord: 30
        }
        var s = tier + 8 * log2(1 + Double(entry.useCount))
        if let previousWord, let first = entry.words.first {
            let pairs = data.bigrams[previousWord.lowercased()]?[first.lowercased()] ?? 0
            s += 6 * log2(1 + Double(pairs))
        }
        if entry.pinned { s += 10 }
        if let last = entry.lastUsed, now.timeIntervalSince(last) < 86_400 { s += 5 }
        return s
    }

    private func ranked(_ scored: [(Suggestion, Double)], limit: Int) -> [Suggestion] {
        var seen = Set<String>()
        return scored
            .sorted { a, b in
                if a.1 != b.1 { return a.1 > b.1 }
                if a.0.breathsSaved != b.0.breathsSaved { return a.0.breathsSaved > b.0.breathsSaved }
                return a.0.text < b.0.text
            }
            .map(\.0)
            .filter { seen.insert($0.text.lowercased()).inserted }
            .prefix(limit)
            .map { $0 }
    }
}
