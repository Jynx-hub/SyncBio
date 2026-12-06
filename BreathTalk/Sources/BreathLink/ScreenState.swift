import Foundation
import BreathCore

/// One phrase-board row as the phone shows it: the shortcut, its Morse and what it says.
public struct BoardPhrase: Codable, Sendable, Equatable {
    public var shortcut: String
    /// Dots and dashes, letters split by a space (W → ".--").
    public var code: String
    public var text: String

    public init(shortcut: String, code: String, text: String) {
        self.shortcut = shortcut
        self.code = code
        self.text = text
    }

    /// The phrase board as written, in the order it's shown.
    public static var board: [BoardPhrase] {
        PhraseBoard.phrases.map { BoardPhrase(shortcut: $0.shortcut, code: $0.code, text: $0.text) }
    }

    /// The board as this vocabulary will speak it: each shortcut with the phrase it says now (the user may have edited
    /// it), and a shortcut that says no phrase left off, so the phone never promises one the Mac won't speak.
    public static func board(for vocabulary: Vocabulary) -> [BoardPhrase] {
        PhraseBoard.phrases.compactMap { phrase in
            vocabulary.phrase(forShortcut: phrase.shortcut)
                .map { BoardPhrase(shortcut: phrase.shortcut, code: phrase.code, text: $0.text) }
        }
    }

    /// Breaths to breathe the shortcut.
    public var breaths: Int { code.filter { $0 != " " }.count }
}

/// What the Mac is spelling, for the phone's Talk screen. Sent whenever it changes; the phone shows it as is and runs
/// no timer of its own, so the two never disagree.
public struct ScreenState: Codable, Sendable, Equatable {
    /// Dots and dashes of the letter being breathed (`.-`).
    public var symbols: String
    /// The word spelled so far.
    public var word: String
    /// What has been said in this sentence.
    public var said: [String]
    /// The last thing spoken aloud.
    public var spoken: String?
    /// The shortcut of the phrase that will be spoken if the user stays still ("W").
    public var phrase: String?
    /// That phrase's text, so the phone can show it even when it isn't on the board (a learned phrase).
    public var phraseText: String?
    /// Whole seconds until that phrase is spoken.
    public var speaksIn: Int?
    /// Whole seconds left to start a breath that keeps spelling instead, rounded down since it's a deadline (0: too late,
    /// stay still).
    public var breatheWithin: Int?
    /// No breath is forming: the next one can start.
    public var ready: Bool
    /// "Weak signal: adjust the band" and the like (`BreathTalkEngine.signalWarning`); nil while all is well, and from
    /// older Macs.
    public var signal: String? = nil

    public init(symbols: String = "", word: String = "", said: [String] = [], spoken: String? = nil, phrase: String? = nil,
                phraseText: String? = nil, speaksIn: Int? = nil, breatheWithin: Int? = nil, ready: Bool = true) {
        self.symbols = symbols
        self.word = word
        self.said = said
        self.spoken = spoken
        self.phrase = phrase
        self.phraseText = phraseText
        self.speaksIn = speaksIn
        self.breatheWithin = breatheWithin
        self.ready = ready
    }

    /// The engine's state now. `speaksIn` rounds up, so the screen never shows 0 before the phrase is spoken;
    /// `breatheWithin` rounds down, so it never promises more time than there is.
    public init(engine: BreathTalkEngine, lastSpoken: String?) {
        let countdown = engine.phraseCountdown
        self.init(symbols: String(engine.decoder.symbols.map(\.kind.rawValue)),
                  word: engine.composer.currentWord,
                  said: engine.composer.sentence,
                  spoken: lastSpoken,
                  phrase: countdown?.entry.shortcut,
                  phraseText: countdown?.entry.text,
                  speaksIn: countdown.map { Int($0.speaksIn.rounded(.up)) },
                  breatheWithin: countdown.map { Int($0.startBreathWithin.rounded(.down)) },
                  ready: !engine.isPending)
        signal = engine.signalWarning
    }
}
