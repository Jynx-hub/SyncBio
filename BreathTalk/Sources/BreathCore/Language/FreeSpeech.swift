import Foundation

/// Offline, versioned word codes. Append words at the end of the frozen list; never reorder.
/// Permanent codes start with . (8 frequent words, 4 symbols) or - (up to 512 words, 10 symbols).
/// This is a dictionary protocol, not Morse and not the temporary two-symbol menu protocol.
public struct BreathDictionary: Sendable {
    public struct Entry: Sendable, Equatable {
        public let word: String
        public let code: String
        public var instruction: String { code.map { $0 == "." ? "short" : "long" }.joined(separator: " · ") }
    }
    public static let version = 1
    private static let frozen = """
    i you want need yes no help stop
    we they he she it me us them my your our their his her this that these those
    am is are was were be been have has had do does did can could will would should may must
    not and or but because if so then with without for from to of in on at by about before after
    what who when where why how which please thanks sorry hello goodbye okay again now later today tomorrow yesterday
    feel think know like love hate hope believe remember understand mean see hear listen look read write say talk tell ask answer
    go come stay leave move turn sit stand walk run wait start finish rest sleep wake eat drink take give get make find bring hold
    water food juice coffee tea milk breakfast lunch dinner snack hungry thirsty full tired happy sad angry worried scared calm bored
    good bad better worse fine okay sick dizzy cold hot warm comfortable uncomfortable ready busy alone together safe unsafe
    pain hurt nurse doctor medicine hospital home room bed chair bathroom toilet blanket pillow light phone glasses family friend mother father mom dad sister brother child
    head face eyes ears nose mouth throat chest back stomach arm hand finger leg foot feet left right up down inside outside here there
    more less much many little big small enough all some any none another other different same new old first last next every always never sometimes often
    time day night morning evening week month year minute hour second soon early late slow fast quiet loud easy hard possible important
    open close change clean wash work school music book movie game news computer message call visit meet play learn try choose share pay buy
    one two three four five six seven eight nine ten zero hundred name number address place person people thing way life world question reason problem
    thank welcome excuse repeat explain show check touch breathe cough smile cry hurtful emergency toilet paper towel temperature painkiller
    shirt shoes window door air fan heat cool dark bright warmest headache nausea itching pressure sharp dull sore weak strong the a an
    """
    public let entries: [Entry]
    public init() {
        var seen = Set<String>()
        let words = Self.frozen.split(whereSeparator: \.isWhitespace).map(String.init).filter { seen.insert($0).inserted }
        precondition(words.count <= 520)
        entries = words.enumerated().map { index, word in
            let prefix = index < 8 ? "." : "-"
            let bits = index < 8 ? 3 : 9
            let number = index < 8 ? index : index - 8
            let suffix = (0..<bits).reversed().map { (number & (1 << $0)) == 0 ? "." : "-" }.joined()
            return Entry(word: word, code: prefix + suffix)
        }
    }
    public func lookup(_ word: String) -> Entry? { entries.first { $0.word == word.lowercased() } }
    public func decode(_ code: String) -> Entry? { entries.first { $0.code == code } }
    public func search(_ prefix: String) -> [Entry] {
        entries.filter { $0.word.hasPrefix(prefix.lowercased()) }
    }
    /// Transparent local next-word heuristic; never claims to be an LLM.
    public func ranked(after words: [String]) -> [Entry] {
        let next: [String: [String]] = [
            "i": ["want", "need", "feel", "am", "have", "can", "think", "like"],
            "you": ["are", "can", "have", "want", "need"],
            "want": ["to", "water", "food", "more", "help"],
            "need": ["help", "water", "to", "medicine", "rest"],
            "feel": ["tired", "good", "cold", "sick", "better", "sad"],
            "am": ["tired", "happy", "cold", "okay", "sorry"],
            "to": ["go", "see", "talk", "eat", "sleep", "get", "come"],
            "go": ["home", "outside", "to", "now", "there"],
            "the": ["doctor", "room", "bathroom", "bed"],
            "my": ["family", "head", "phone", "back", "friend"],
            "is": ["good", "bad", "here", "there", "cold", "hot"],
            "can": ["you", "i", "help", "see", "go"],
            "please": ["help", "wait", "call", "bring", "repeat"]
        ]
        let preferred = words.last.flatMap { next[$0.lowercased()] } ?? ["i", "you", "we", "please", "what", "yes", "no", "help"]
        var seen = Set<String>()
        return (preferred.compactMap(lookup) + entries).filter { seen.insert($0.word).inserted }
    }
}

/// Local free-speech composition. A frozen two-symbol menu previews a choice; a third short confirms,
/// a third long rejects. Direct dictionary entry uses its own prefix-free code followed by confirmation.
/// Call start only after an intentional Go/start gesture. Stop on disconnect or mode switch.
public struct FreeSpeechComposer: Sendable {
    public struct Card: Sendable, Equatable {
        public let label: String
        public let code: String
    }
    public enum Event: Sendable, Equatable {
        case ignored, pending, preview(String), rejected, invalid, changed, spoken(String)
    }
    private enum Screen: Sendable { case words, controls, more, search, searchControls, alphabet, dictionary }
    private enum Action: Sendable {
        case word(String), controls, more, words, speak, undo, clear, search, searchControls
        case nextWords, nextMatches, addLetter, group(String), backspace, usePrefix, dictionary
    }
    public let dictionary: BreathDictionary
    public private(set) var words: [String] = []
    public private(set) var prefix = ""
    public private(set) var pattern = ""
    public private(set) var candidate: String?
    public private(set) var armed = false
    private var screen = Screen.words
    private var actions: [Action] = []
    private var labels: [String] = []
    private var preview: Action?
    private var preferredWords: [String] = []
    private var knownWords: [String] = []
    private var wordPage = 0
    private var matchPage = 0
    private var alphabet = "abcdefghijklmnopqrstuvwxyz0123456789-'"
    private static let allCharacters = "abcdefghijklmnopqrstuvwxyz0123456789-'"
    private static let menuCodes = ["..", ".-", "-.", "--"]
    public init(dictionary: BreathDictionary = BreathDictionary()) {
        self.dictionary = dictionary
        rebuild()
    }
    public var draft: String { words.joined(separator: " ") }
    public var directDictionaryEntry: Bool { screen == .dictionary }
    public var cards: [Card] { zip(labels, Self.menuCodes).map { Card(label: $0.0, code: $0.1) } }
    public func search(_ query: String) -> [BreathDictionary.Entry] { dictionary.search(query) }
    /// Refresh only at a clean word-menu boundary. An in-progress code always keeps its meaning.
    public mutating func personalize(preferred: [String], known: [String]) {
        guard screen == .words, pattern.isEmpty, candidate == nil else { return }
        preferredWords = Self.validWords(preferred)
        knownWords = Self.validWords(known)
        wordPage = 0
        rebuild()
    }
    private static func validWords(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.map { $0.lowercased() }.filter { word in
            !word.isEmpty && word.count <= 64 && word.allSatisfy { allCharacters.contains($0) } && seen.insert(word).inserted
        }
    }
    private var rankedWords: [String] {
        Self.validWords(preferredWords + dictionary.ranked(after: words).map(\.word) + knownWords)
    }
    public func searchWords(_ query: String) -> [String] {
        Self.validWords(dictionary.search(query).map(\.word) + knownWords.filter { $0.hasPrefix(query.lowercased()) })
    }
    public mutating func start() { resetInput(); armed = true }
    public mutating func stop() { armed = false; resetInput(); prefix = ""; wordPage = 0; screen = .words; rebuild() }
    public mutating func resetInput() { pattern = ""; preview = nil; candidate = nil }
    public mutating func feed(_ symbol: Character, reliable: Bool = true) -> Event {
        guard armed else { return .ignored }
        guard reliable, symbol == "." || symbol == "-" else { resetInput(); return .invalid }
        if let action = preview {
            resetInput()
            guard symbol == "." else { return .rejected }
            return apply(action)
        }
        pattern.append(symbol)
        if directDictionaryEntry {
            if let entry = dictionary.decode(pattern) {
                preview = .word(entry.word); candidate = entry.word; return .preview(entry.word)
            }
            guard dictionary.entries.contains(where: { $0.code.hasPrefix(pattern) }) else { resetInput(); return .invalid }
            return .pending
        }
        guard pattern.count == 2 else { return .pending }
        guard let i = Self.menuCodes.firstIndex(of: pattern), actions.indices.contains(i) else { resetInput(); return .invalid }
        preview = actions[i]; candidate = labels[i]
        return .preview(labels[i])
    }
    private mutating func apply(_ action: Action) -> Event {
        switch action {
        case .word(let text):
            guard words.count < 128 else { return .invalid }; words.append(text); prefix = ""; wordPage = 0; screen = .words
        case .controls: screen = .controls
        case .more: screen = .more
        case .words: screen = .words
        case .speak:
            guard !words.isEmpty else { rebuild(); return .invalid }
            let text = draft; words = []; wordPage = 0; screen = .words; rebuild(); return .spoken(text)
        case .undo: if !words.isEmpty { words.removeLast() }; wordPage = 0; screen = .words
        case .clear: words = []; prefix = ""; wordPage = 0; screen = .words
        case .search: prefix = ""; matchPage = 0; screen = .search
        case .searchControls: screen = .searchControls
        case .nextWords: wordPage = (wordPage + 1) % max(1, (rankedWords.count + 2) / 3); screen = .words
        case .nextMatches: matchPage = (matchPage + 1) % max(1, (searchWords(prefix).count + 1) / 2); screen = .search
        case .addLetter: alphabet = Self.allCharacters; screen = .alphabet
        case .group(let group):
            if group.count == 1 { guard prefix.count < 64 else { return .invalid }; prefix += group; matchPage = 0; screen = .search }
            else { alphabet = group; screen = .alphabet }
        case .backspace: if !prefix.isEmpty { prefix.removeLast() }; matchPage = 0; screen = .search
        case .usePrefix:
            guard !prefix.isEmpty, words.count < 128 else { rebuild(); return .invalid }
            words.append(prefix); prefix = ""; wordPage = 0; screen = .words
        case .dictionary: screen = .dictionary
        }
        rebuild(); return .changed
    }
    private mutating func rebuild() {
        var items: [(String, Action)] = []
        switch screen {
        case .words:
            items = rankedWords.dropFirst(wordPage * 3).prefix(3).map { ($0, .word($0)) }
            items.append(("Controls", .controls))
        case .controls: items = [("Speak", .speak), ("Search / spell", .search), ("Undo word", .undo), ("More controls", .more)]
        case .more: items = [("More words", .nextWords), ("Dictionary code", .dictionary), ("Clear draft", .clear), ("Back", .words)]
        case .search:
            items = searchWords(prefix).dropFirst(matchPage * 2).prefix(2).map { ($0, .word($0)) }
            items += [("Add letter", .addLetter), ("Search controls", .searchControls)]
        case .searchControls: items = [("Next matches", .nextMatches), ("Delete letter", .backspace), ("Use spelling", .usePrefix), ("Back to draft", .words)]
        case .alphabet:
            let chars = Array(alphabet), chunk = max(1, (chars.count + 2) / 3)
            items = stride(from: 0, to: chars.count, by: chunk).map { start in
                let group = String(chars[start..<min(chars.count, start + chunk)])
                return (group, .group(group))
            }
            items.append(("Search controls", .searchControls))
        case .dictionary: break
        }
        labels = items.map { $0.0 }; actions = items.map { $0.1 }
    }
}
