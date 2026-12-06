import Foundation

/// Something the engine wants done in the outside world.
public enum Effect: Sendable, Equatable {
    case speak(String)
    /// Buzz the band to confirm (a letter, or SOS).
    case buzz
    /// Tell the user to start: the detector has settled, so breaths can be found from now on. The band lights green and
    /// pulses, unlike the steady confirming buzz.
    case cueStart
}

/// Builds words from decoded letters, speaks each one as soon as it finishes, and handles phrase shortcuts and
/// suggestions.
///
/// - A word finishes at the word gap, or on ACCEPT, and is spoken right away.
/// - With nothing said yet, a phrase shortcut ("W") followed by the word gap speaks its phrase ("I need water").
/// - ACCEPT takes the highlighted suggestion, NEXT moves the highlight, SPEAK says the whole sentence again.
/// - In the wave game, `wordChoices()` deals each round's words and `say(choice:)` speaks the one picked.
public final class Composer {
    public private(set) var vocabulary: Vocabulary
    /// What has been said so far in this sentence (words and phrases).
    public private(set) var sentence: [String] = []
    public private(set) var currentWord = ""
    public private(set) var suggestions: [Suggestion] = []
    public private(set) var selected = 0
    /// The letter last added, after choosing between an uncertain letter's readings.
    public private(set) var lastLetter: Character?
    public private(set) var saveError: String?
    /// The caregiver's question from the last reply menu; it steers the ranking until the sentence ends or it goes stale.
    public private(set) var heard: HeardQuestion?
    /// Rank with the sentence so far, sentences said before and the heard question. Off ranks as the vocabulary alone
    /// (the `word-cost` eval's "before").
    public var ranksWithContext = true
    private let store: VocabularyStore?
    private let clock: () -> Date

    public init(vocabulary: Vocabulary = Vocabulary(), store: VocabularyStore? = nil, clock: @escaping () -> Date = Date.init) {
        self.vocabulary = vocabulary
        self.store = store
        self.clock = clock
    }

    /// Loads the vocabulary from `store`, falling back to the seed list. A saved one gets any newer board phrases.
    public convenience init(store: VocabularyStore, clock: @escaping () -> Date = Date.init) {
        let data = store.load()?.addingMissingBoardPhrases() ?? .seed()
        self.init(vocabulary: Vocabulary(data: data), store: store, clock: clock)
    }

    /// The phrase that will be spoken at the word gap if no other breath comes first.
    public var phraseCandidate: VocabEntry? {
        sentence.isEmpty ? vocabulary.phrase(forShortcut: currentWord) : nil
    }

    public func handle(_ output: DecoderOutput) -> [Effect] {
        switch output {
        case .letter(let letter, let alternates):
            // An uncertain breath could have been another letter; take the first reading that still spells a known
            // word or shortcut.
            let chosen = ([letter] + alternates).first { vocabulary.continues(currentWord + String($0)) } ?? letter
            currentWord.append(chosen)
            lastLetter = chosen
            refreshSuggestions()
            return []
        case .command(.accept):
            return accept()
        case .command(.next):
            if !suggestions.isEmpty { selected = (selected + 1) % suggestions.count }
            return []
        case .command(.undo):
            if undoLetter() == nil { _ = undoWord() }
            return []
        case .command(.speak):
            var effects = finishWord()
            if !sentence.isEmpty { effects.append(.speak(sentence.joined(separator: " "))) }
            endSentence()
            return effects
        case .sos:
            return emergency()
        case .invalid:
            return []
        case .wordGap:
            return finishWord()
        case .idle:
            endSentence()
            return []
        }
    }

    // MARK: The wave game

    /// Word options for the wave game after what's been said so far, best first. What was just said is left out, and so
    /// is its last word ("water" after "I need water"). Never empty: the seed list stands in if nothing is left.
    public func wordChoices() -> [VocabEntry] {
        var excluded = Set(sentence.suffix(1).map { $0.lowercased() })
        if let lastWord { excluded.insert(lastWord) }
        let choices = vocabulary.choices(after: lastWord, excluding: excluded, now: clock(), context: rankingContext)
        return choices.isEmpty ? SeedVocabulary.entries() : choices
    }

    /// Speaks a word or phrase the wave game picked, learning from it as spelling would.
    public func say(choice: WaveChoice) -> [Effect] {
        choice.isPhrase ? say(phrase: choice.text) : say(word: choice.text)
    }

    /// Takes the caregiver's question (a reply menu's transcript) as ranking context. Nil or blank forgets it.
    public func hear(_ transcript: String?) {
        heard = HeardQuestion(transcript: transcript, at: clock())
        refreshSuggestions()
    }

    /// Ends the sentence: a sentence said twice becomes a phrase. The heard question is forgotten.
    public func endSentence() {
        heard = nil
        guard !sentence.isEmpty else { return }
        let words = sentence.flatMap { $0.split(separator: " ").map(String.init) }
        if sentence.count >= 2 { vocabulary.learnSentence(words, now: clock()) }
        sentence = []
        save()
        refreshSuggestions()
    }

    // MARK: Undo

    /// Drops the last letter of the word being spelled; nil when there's none.
    public func undoLetter() -> Character? {
        guard let letter = currentWord.popLast() else { return nil }
        lastLetter = currentWord.last
        refreshSuggestions()
        return letter
    }

    /// Drops the last word or phrase said from the sentence; nil when there's none. What it taught the vocabulary
    /// stays.
    public func undoWord() -> String? {
        guard let word = sentence.popLast() else { return nil }
        refreshSuggestions()
        return word
    }

    private func accept() -> [Effect] {
        guard suggestions.indices.contains(selected) else { return finishWord() }
        let choice = suggestions[selected]
        currentWord = ""
        defer { refreshSuggestions() }
        if choice.isPhrase { return say(phrase: choice.text) }
        return say(word: choice.text)
    }

    private func finishWord() -> [Effect] {
        guard !currentWord.isEmpty else { return [] }
        let typed = currentWord
        let phrase = phraseCandidate
        currentWord = ""
        defer { refreshSuggestions() }
        if typed == "SOS" { return emergency() }
        if let phrase { return say(phrase: phrase.text) }
        return say(word: typed.lowercased())
    }

    private func say(word: String) -> [Effect] {
        vocabulary.learnWord(word, previous: lastWord, now: clock())
        sentence.append(word)
        save()
        return [.speak(word)]
    }

    private func say(phrase: String) -> [Effect] {
        vocabulary.learnPhraseUse(phrase, now: clock())
        sentence.append(phrase)
        save()
        return [.speak(phrase)]
    }

    private func emergency() -> [Effect] {
        currentWord = ""
        refreshSuggestions()
        return [.speak(PhraseBoard.emergency), .speak(PhraseBoard.emergency), .buzz]
    }

    /// What ranking may use now: nothing when `ranksWithContext` is off.
    var rankingContext: RankingContext {
        guard ranksWithContext else { return .none }
        let now = clock()
        return RankingContext(sentence: sentence.flatMap { $0.split(separator: " ").map(String.init) },
                              heard: heard.flatMap { $0.isFresh(now: now) ? $0 : nil })
    }

    var lastWord: String? {
        sentence.last?.split(separator: " ").last.map { Vocabulary.letters($0).lowercased() }
    }

    private func refreshSuggestions() {
        selected = 0
        if currentWord.isEmpty {
            suggestions = lastWord.map { vocabulary.nextWords(after: $0, now: clock(), context: rankingContext) } ?? []
        } else {
            suggestions = vocabulary.suggestions(prefix: currentWord, previousWord: lastWord, now: clock(),
                                                 context: rankingContext)
        }
    }

    private func save() {
        guard let store else { return }
        do {
            try store.save(vocabulary.data)
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }
}
