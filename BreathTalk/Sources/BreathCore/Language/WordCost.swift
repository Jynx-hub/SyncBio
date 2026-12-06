import Foundation

/// Breaths and picks per word on fixed sample sentences, with and without context ranking. Drives a real `Composer`
/// (in-memory store, fixed clock), so it measures the ranking the user gets. Pure local computation.
public enum WordCost {
    /// One sentence: the caregiver's question (if any) and what the user says. Each target is a word, or a whole phrase.
    public struct Sample: Sendable {
        public var question: String?
        public var targets: [Target]

        public init(question: String? = nil, _ targets: [Target]) {
            self.question = question
            self.targets = targets
        }
    }

    public struct Target: Sendable, ExpressibleByStringLiteral {
        public var text: String
        public var isPhrase: Bool

        public init(_ text: String, phrase: Bool = false) {
            self.text = text
            isPhrase = phrase
        }

        public init(stringLiteral text: String) { self.init(text) }

        public static func phrase(_ text: String) -> Target { Target(text, phrase: true) }
    }

    public static let samples: [Sample] = [
        Sample(question: "Do you want some water?", [.phrase("Yes")]),
        Sample(question: "Would you like water or juice?", ["juice", "please"]),
        Sample([.phrase("I need water")]),
        Sample(["my", "back", "hurts"]),
        Sample(["i", "feel", "cold"]),
        Sample(question: "Are you in pain?", [.phrase("Yes"), "my", "chest"]),
        Sample(["please", "turn", "off", "the", "light"]),
        Sample(["i", "want", "my", "blanket"]),
        Sample(question: "Tea or coffee?", ["coffee"]),
        Sample(["call", "my", "mom"]),
        Sample(["i", "am", "tired"]),
        Sample(["i", "want", "to", "sleep"]),
    ]

    public struct Report: Sendable, Equatable {
        public var sentences = 0
        public var passes = 0
        public var words = 0
        /// Cheapest way to say each target in Morse: shortcut, a prefix then suggestions, or spelling it all.
        public var morseBreaths = 0
        /// Spelling every target letter by letter.
        public var spelledBreaths = 0
        /// Wave game: the target was the first choice dealt.
        public var firstChoice = 0
        /// Wave game: the target was on the first page.
        public var firstPage = 0
        /// Wave game: pages waited through before the target's, summed.
        public var pagesWaited = 0
        /// Wave game: the target wasn't among the choices at all.
        public var notOffered = 0

        public var morsePerWord: Double { words == 0 ? 0 : Double(morseBreaths) / Double(words) }
        public var spelledPerWord: Double { words == 0 ? 0 : Double(spelledBreaths) / Double(words) }
        public var firstChoiceRate: Double { words == 0 ? 0 : Double(firstChoice) / Double(words) }
        public var firstPageRate: Double { words == 0 ? 0 : Double(firstPage) / Double(words) }
        public var pagesPerWord: Double { words == 0 ? 0 : Double(pagesWaited) / Double(words) }
    }

    /// Runs `samples` `passes` times through a fresh composer; later passes measure learning from what was said.
    public static func run(samples: [Sample] = samples, passes: Int = 2, context: Bool,
                           choicesPerPage: Int = WaveGame.Config().choiceCount) -> Report {
        var time = Date(timeIntervalSince1970: 1_000_000)
        let composer = Composer(store: InMemoryVocabularyStore(), clock: { time })
        composer.ranksWithContext = context
        var report = Report(sentences: samples.count, passes: passes)
        for _ in 0..<passes {
            for sample in samples {
                composer.hear(sample.question)
                for target in sample.targets {
                    report.words += 1
                    report.spelledBreaths += MorseTable.breaths(Vocabulary.letters(target.text))
                    report.morseBreaths += morseCost(target, composer: composer, now: time)
                    let choices = composer.wordChoices()
                    if let index = choices.firstIndex(where: { $0.text.lowercased() == target.text.lowercased() }) {
                        if index == 0 { report.firstChoice += 1 }
                        if index < choicesPerPage { report.firstPage += 1 }
                        report.pagesWaited += index / choicesPerPage
                    } else {
                        report.notOffered += 1
                    }
                    // As the game would: a one-word board entry ("Yes") is a word, not a phrase.
                    _ = composer.say(choice: WaveChoice(text: target.text, isPhrase: target.text.contains(" "), pattern: []))
                    time += 5
                }
                composer.endSentence()
                time += 60
            }
        }
        return report
    }

    /// The fewest breaths to say `target` now: its shortcut at the start of a sentence, some letters then NEXT…ACCEPT
    /// on a suggestion in the top three, or spelling it.
    static func morseCost(_ target: Target, composer: Composer, now: Date) -> Int {
        let letters = Vocabulary.letters(target.text)
        let key = target.text.lowercased()
        var best = MorseTable.breaths(letters)
        let vocabulary = composer.vocabulary
        if target.isPhrase, composer.sentence.isEmpty,
           let shortcut = vocabulary.entries.first(where: { $0.text.lowercased() == key && $0.isPhrase })?.shortcut
               ?? vocabulary.entries.first(where: { $0.text.lowercased() == key })?.shortcut {
            best = min(best, MorseTable.breaths(shortcut))
        }
        let context = composer.rankingContext
        for length in 0..<letters.count {
            let prefix = String(letters.prefix(length))
            let suggestions: [Suggestion]
            if prefix.isEmpty {
                suggestions = composer.lastWord.map { vocabulary.nextWords(after: $0, now: now, context: context) } ?? []
            } else {
                suggestions = vocabulary.suggestions(prefix: prefix, previousWord: composer.lastWord, now: now,
                                                     context: context)
            }
            if let rank = suggestions.firstIndex(where: { $0.text.lowercased() == key }) {
                best = min(best, MorseTable.breaths(prefix) + rank * Command.next.breaths + Command.accept.breaths)
            }
        }
        return best
    }
}
