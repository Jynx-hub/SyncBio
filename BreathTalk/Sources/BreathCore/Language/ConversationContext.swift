import Foundation

/// What the caregiver just asked, read for ranking: the options offered ("water or juice"), the words that matter, and
/// whether Yes/No answers it. Parsing mirrors `breathcode/offline_replies.py`; both share the same fixture questions.
public struct HeardQuestion: Sendable, Equatable {
    /// A question stops steering the ranking after this long.
    public static let freshFor: TimeInterval = 180

    public var text: String
    public var heardAt: Date
    /// Options offered, lowercased, in the order asked: "Would you like water or juice?" → ["water", "juice"].
    public var alternatives: [String]
    /// The question's words that aren't function words, uppercased like `VocabEntry.words`.
    public var contentWords: [String]
    /// Starts like a yes/no question (are, is, do…) and offers no options.
    public var isYesNo: Bool

    /// Nil for a missing or blank transcript.
    public init?(transcript: String?, at: Date) {
        guard let transcript else { return nil }
        let text = transcript.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !text.isEmpty else { return nil }
        self.text = text
        heardAt = at
        alternatives = Self.alternatives(in: text)
        let tokens = Self.clean(text).split(separator: " ").map(String.init)
        isYesNo = alternatives.isEmpty && Self.yesNoStarts.contains(tokens.first ?? "")
        var seen = Set<String>()
        contentWords = tokens.map { Vocabulary.letters($0) }
            .filter { !$0.isEmpty && !Self.stopwords.contains($0.lowercased()) && seen.insert($0).inserted }
    }

    public func isFresh(now: Date) -> Bool { now.timeIntervalSince(heardAt) < Self.freshFor }

    /// Every word of every offered option, uppercased.
    var alternativeWords: Set<String> {
        Set(alternatives.flatMap { $0.split(separator: " ").map { Vocabulary.letters($0) } }.filter { !$0.isEmpty })
    }

    // MARK: Parsing

    static let yesNoStarts: Set<String> = ["are", "is", "do", "did", "does", "can", "could", "would", "will", "have",
                                          "has", "should", "shall"]
    static let stopwords: Set<String> = [
        "a", "an", "the", "some", "any", "more", "or", "and", "you", "your", "i", "me", "my", "we", "it", "that", "this",
        "is", "are", "am", "be", "do", "did", "does", "can", "could", "would", "will", "have", "has", "should", "shall",
        "want", "like", "need", "prefer", "to", "of", "in", "on", "at", "for", "with", "what", "which", "how", "who",
        "where", "when", "why", "now", "there", "here", "one", "about", "feel", "feeling", "get",
    ]
    /// Framing words before the options ("would you like …"); the longest that fits is dropped.
    static let leads: [[String]] = {
        var out: [[String]] = []
        for verb in ["do", "would", "will", "could", "can", "did"] {
            for want in ["want", "like", "prefer", "need"] {
                out.append([verb, "you", want, "to", "have"])
                out.append([verb, "you", want])
            }
        }
        for be in ["are", "is"] {
            for subject in ["you", "it", "that", "this"] { out.append([be, subject]) }
        }
        out += [["you", "want"], ["which", "would", "you", "like"], ["which", "do", "you", "want"], ["which", "one"],
                ["which"], ["what", "about"]]
        return out.sorted { $0.count > $1.count }
    }()
    static let articles: Set<String> = ["some", "a", "an", "the", "more", "any"]

    static func clean(_ text: String) -> String {
        var q = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while let last = q.last, "?.!".contains(last) { q.removeLast() }
        return q.trimmingCharacters(in: .whitespaces)
    }

    /// "Tea, coffee or milk?" → ["tea", "coffee", "milk"]; [] unless at least two options are offered.
    static func alternatives(in text: String) -> [String] {
        let spaced = clean(text).replacingOccurrences(of: ",", with: " , ")
        var tokens = spaced.split(separator: " ").map(String.init)
        guard tokens.contains("or") else { return [] }
        if let lead = leads.first(where: { tokens.starts(with: $0) && tokens.count > $0.count }) {
            tokens.removeFirst(lead.count)
        }
        var parts: [[String]] = [[]]
        for token in tokens {
            if token == "," || token == "or" { parts.append([]) } else { parts[parts.count - 1].append(token) }
        }
        var options: [String] = []
        for var part in parts {
            if let first = part.first, articles.contains(first) { part.removeFirst() }
            let option = part.joined(separator: " ")
            if !option.isEmpty, !options.contains(option), part.count <= 3 { options.append(option) }
        }
        return options.count >= 2 ? options : []
    }
}

/// What the ranking may use besides the vocabulary itself: the sentence so far, sentences said before, and the
/// caregiver's question. `.none` ranks exactly as the vocabulary always has.
public struct RankingContext: Sendable, Equatable {
    /// Words said so far in this sentence, phrases split into words.
    public var sentence: [String] = []
    /// The caregiver's question, while fresh.
    public var heard: HeardQuestion? = nil
    /// Use sentences said before (`VocabularyData.sentenceCounts`), including at the start of a sentence.
    public var history = true

    public init(sentence: [String] = [], heard: HeardQuestion? = nil, history: Bool = true) {
        self.sentence = sentence
        self.heard = heard
        self.history = history
    }

    public static let none = RankingContext(history: false)

    public var isNone: Bool { self == .none }
}
