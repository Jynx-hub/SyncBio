import Foundation
import Testing
@testable import BreathCore

@Suite struct VocabularyTests {
    let vocabulary = Vocabulary()

    @Test func shortcutComesFirst() {
        let suggestions = vocabulary.suggestions(prefix: "W", previousWord: nil)
        #expect(suggestions.first?.text == "I need water")
        #expect(suggestions.first?.match == .shortcut)
        #expect(suggestions.allSatisfy { $0.breathsSaved > 0 })
    }

    @Test func phraseInitialsMatch() {
        let suggestions = vocabulary.suggestions(prefix: "INW", previousWord: nil)
        #expect(suggestions.contains { $0.text == "I need water" && $0.match == .initials })
    }

    @Test func wordPrefixRanksCareWordsFirst() {
        #expect(vocabulary.suggestions(prefix: "WA", previousWord: nil).first?.text == "water")
    }

    @Test func breathsSavedCountsMorse() {
        // WATER = .-- .- - . .-. = 10 breaths; WA = 5; ACCEPT = 4; saves 1.
        let water = vocabulary.suggestions(prefix: "WA", previousWord: nil).first { $0.text == "water" }
        #expect(water?.breathsSaved == 1)
    }

    @Test func continuesChecksWordsAndShortcuts() {
        #expect(vocabulary.continues("HEL"))
        #expect(!vocabulary.continues("HEZ"))
        #expect(vocabulary.continues("TY"))
    }

    @Test func learnedWordsWaitForASecondUse() {
        var v = Vocabulary()
        v.learnWord("zebra", previous: nil)
        #expect(v.suggestions(prefix: "ZE", previousWord: nil).isEmpty)
        v.learnWord("zebra", previous: nil)
        #expect(v.suggestions(prefix: "ZE", previousWord: nil).first?.text == "zebra")
    }

    @Test func aSentenceSaidTwiceBecomesAPhrase() {
        var v = Vocabulary()
        v.learnSentence(["my", "back", "hurts"])
        #expect(v.phrase(forShortcut: "MBH") == nil)
        v.learnSentence(["my", "back", "hurts"])
        #expect(v.phrase(forShortcut: "MBH")?.text == "my back hurts")
    }

    @Test func initialsThatSpellAWordArentAShortcut() {
        var v = Vocabulary()
        v.learnSentence(["go", "out"])
        v.learnSentence(["go", "out"])
        #expect(v.entries.contains { $0.text == "go out" && $0.shortcut == nil })
        #expect(v.phrase(forShortcut: "GO") == nil)
    }

    @Test func wordPairsPredictTheNextWord() {
        var v = Vocabulary()
        v.learnWord("need", previous: "i")
        v.learnWord("water", previous: "need")
        #expect(v.nextWords(after: "need").first?.text == "water")
    }
}

@Suite struct ComposerTests {
    private func composer() -> Composer { Composer(store: InMemoryVocabularyStore()) }

    private func feed(_ composer: Composer, _ outputs: [DecoderOutput]) -> [Effect] {
        outputs.flatMap { composer.handle($0) }
    }

    @Test func speaksEachWordWhenItFinishes() {
        let c = composer()
        #expect(feed(c, [.letter("H"), .letter("I")]).isEmpty)
        #expect(feed(c, [.wordGap]) == [.speak("hi")])
        #expect(c.sentence == ["hi"])
    }

    @Test func shortcutAtTheStartSpeaksItsPhrase() {
        let c = composer()
        #expect(feed(c, [.letter("W"), .wordGap]) == [.speak("I need water")])
    }

    @Test func shortcutMidSentenceIsJustALetter() {
        let c = composer()
        _ = feed(c, [.letter("H"), .letter("I"), .wordGap])
        #expect(feed(c, [.letter("W"), .wordGap]) == [.speak("w")])
    }

    @Test func acceptTakesTheHighlightedSuggestion() {
        let c = composer()
        #expect(feed(c, [.letter("W"), .letter("A"), .command(.accept)]) == [.speak("water")])
        #expect(c.currentWord.isEmpty)
    }

    @Test func nextMovesTheHighlight() {
        let c = composer()
        _ = feed(c, [.letter("W")])
        let second = c.suggestions[1].text
        #expect(feed(c, [.command(.next), .command(.accept)]) == [.speak(second)])
    }

    @Test func acceptWithoutSuggestionsFinishesTheWord() {
        let c = composer()
        #expect(feed(c, [.letter("Q"), .letter("Q"), .command(.accept)]) == [.speak("qq")])
    }

    @Test func speakRepeatsTheSentenceAndStartsANewOne() {
        let c = composer()
        _ = feed(c, [.letter("H"), .letter("I"), .wordGap])
        #expect(feed(c, [.letter("Y"), .letter("O"), .letter("U"), .command(.speak)]) == [.speak("you"), .speak("hi you")])
        #expect(c.sentence.isEmpty)
    }

    @Test func sosBreathedOrSpelled() {
        let c = composer()
        let emergency: [Effect] = [.speak(PhraseBoard.emergency), .speak(PhraseBoard.emergency), .buzz]
        #expect(feed(c, [.sos]) == emergency)
        #expect(feed(c, [.letter("S"), .letter("O"), .letter("S"), .wordGap]) == emergency)
    }

    @Test func uncertainLetterTakesTheReadingThatFitsAWord() {
        let c = composer()
        _ = feed(c, [.letter("H"), .letter("E")])
        _ = feed(c, [.letter("Z", alternates: ["L"])])
        #expect(c.currentWord == "HEL")
        _ = feed(c, [.letter("Q", alternates: [])])
        #expect(c.currentWord == "HELQ")  // nothing better on offer
    }

    @Test func idleEndsTheSentence() {
        let c = composer()
        _ = feed(c, [.letter("H"), .letter("I"), .wordGap, .idle])
        #expect(c.sentence.isEmpty)
        #expect(feed(c, [.letter("W"), .wordGap]) == [.speak("I need water")])
    }

    @Test func vocabularyPersists() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "breathtalk-\(UUID().uuidString)/vocabulary.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = JSONVocabularyStore(url: url)
        let c = Composer(store: store)
        _ = feed(c, [.letter("Z"), .letter("E"), .letter("D"), .wordGap])
        let reloaded = Composer(store: JSONVocabularyStore(url: url))
        #expect(reloaded.vocabulary.entries.contains { $0.text == "zed" && $0.origin == .learned })

        try Data("not json".utf8).write(to: url)
        #expect(JSONVocabularyStore(url: url).load() == nil)
        #expect(Composer(store: JSONVocabularyStore(url: url)).vocabulary.entries == SeedVocabulary.entries())
    }

    // MARK: The phrase board (gate G2)

    @Test func theBoardCoversTheCoreNeedsFirst() {
        let board = PhraseBoard.phrases
        #expect(board.count == 13)
        #expect(board.prefix(6).map(\.text) == ["Yes", "No", "I'm in pain", "I need water", "Please help me", "Please call the nurse"])
        #expect(Set(board.map(\.shortcut)).count == board.count, "no shortcut twice")
        #expect(board.allSatisfy { !PhraseBoard.reservedShortcuts.contains($0.shortcut) })
        #expect(board.allSatisfy { $0.text != PhraseBoard.emergency }, "SOS stays its own thing")
        let water = board.first { $0.shortcut == "W" }
        #expect(water?.code == ".--" && water?.breaths == 3)
        #expect(board.first { $0.shortcut == "TY" }?.code == "- -.--")
        // Every board phrase is in the wave game's order too, so a new user meets them most urgent first.
        #expect(Set(board.map(\.text)) == Set(PhraseBoard.gameOrder))
    }

    @Test func hThenThePauseSpeaksForHelp() {
        #expect(feed(composer(), [.letter("H"), .wordGap]) == [.speak("Please help me")])
        #expect(feed(composer(), [.letter("H"), .letter("E"), .letter("L"), .letter("P"), .wordGap]) == [.speak("help")])
    }

    @Test func everyBoardShortcutSpeaksItsPhrase() {
        for phrase in PhraseBoard.phrases {
            let letters = phrase.shortcut.map { DecoderOutput.letter($0) }
            #expect(feed(composer(), letters + [.wordGap]) == [.speak(phrase.text)])
        }
    }

    @Test func anOlderSavedVocabularyGetsNewBoardPhrases() throws {
        // Saved before "Please help me" joined the board, with the user's own edit to the water phrase.
        var old = VocabularyData.seed()
        old.entries.removeAll { $0.shortcut == "H" }
        if let i = old.entries.firstIndex(where: { $0.shortcut == "W" }) { old.entries[i].text = "Water please" }
        let store = InMemoryVocabularyStore()
        try store.save(old)
        let c = Composer(store: store)
        #expect(c.vocabulary.phrase(forShortcut: "H")?.text == "Please help me")
        #expect(c.vocabulary.phrase(forShortcut: "W")?.text == "Water please", "the user's edit stays")
        #expect(!c.vocabulary.entries.contains { $0.text == "I need water" }, "W is taken, so the board's isn't added back")
        #expect(VocabularyData.seed().addingMissingBoardPhrases() == .seed(), "nothing to add to a current list")
    }

    @Test func aLearnedPhraseGetsItsBoardShortcutButTheUsersOwnStays() throws {
        // "please help me" was said twice before H joined the board, so it was learned with the initials PHM.
        var old = VocabularyData.seed()
        old.entries.removeAll { $0.shortcut == "H" }
        old.entries.append(VocabEntry(text: "please help me", shortcut: "PHM", useCount: 2, origin: .learned))
        let c = Composer(store: InMemoryVocabularyStore(old))
        #expect(c.vocabulary.phrase(forShortcut: "H")?.text == "please help me")
        #expect(c.vocabulary.entries.filter { $0.text.lowercased() == "please help me" }.count == 1, "not added twice")

        // A phrase the user wrote keeps its own shortcut, and H stays free for them.
        var mine = VocabularyData.seed()
        mine.entries.removeAll { $0.shortcut == "H" }
        mine.entries.append(VocabEntry(text: "Please help me", shortcut: "PH", origin: .user))
        let d = Composer(store: InMemoryVocabularyStore(mine))
        #expect(d.vocabulary.phrase(forShortcut: "H") == nil)
        #expect(d.vocabulary.phrase(forShortcut: "PH")?.text == "Please help me")
    }
}
