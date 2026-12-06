import Foundation

/// Takes back the last pick or letter with one long breath: held 9 s or more on the spacebar or the phone's hold button
/// (a dash is 5–6 s). On the band, Morse has the UNDO command instead (`----`, four long breaths, `Command.undo`).
///
/// On the band no single breath can be told apart reliably. Heart rate stops climbing after about 7 s however long the
/// inhale, and slow heart-rate swings stretched a third of the dashes on the recordings of 2026-12-05 past 6 s, so
/// length can't. Height can't either: with a calm settle (threshold at the 4 bpm floor) Steven's ordinary deliberate
/// breaths rose 15–20 bpm, about 5× the threshold, as high as simulated 12 s deep inhales. `depthFactor` keeps the
/// height rule for trying it; it's off by default.
public struct UndoGesture: Sendable, Equatable {
    /// Held this long (spacebar, hold button), in seconds.
    public var timedSeconds = 9.0
    /// A detected long breath rising at least this many times the uncapped breath threshold is an undo; nil (the
    /// default) never.
    public var depthFactor: Double? = nil

    public init() {}

    public static let `default` = UndoGesture()

    /// Whether `breath`, classified as `symbol`, is an undo. `sigma` and `uncappedThreshold` come from the detector.
    public func matches(_ symbol: Symbol, _ breath: BreathEvent, sigma: Double?, uncappedThreshold: Double?) -> Bool {
        guard symbol.kind == .dash else { return false }
        if breath.origin == .direct { return breath.end - breath.start >= timedSeconds }
        guard let depthFactor, let sigma, let uncappedThreshold else { return false }
        return breath.peak * sigma >= depthFactor * uncappedThreshold
    }
}

/// What an undo took back.
public enum UndoResult: Sendable, Equatable {
    /// The dots and dashes of the letter being breathed.
    case clearedSymbols(String)
    /// The last letter of the word being spelled.
    case removedLetter(Character)
    /// The last word or phrase said (spoken already; it's dropped from the sentence).
    case removedWord(String)
    /// The game's part-way word: the ball went back to the start.
    case cancelledWord
    /// Cross-off: the last beat (its letter, B / H / I / E) was taken back, and the options it crossed off are back.
    case removedBeat(String)
    /// Nothing to take back.
    case nothing

    public var text: String {
        switch self {
        case .clearedSymbols(let code): "undo: cleared " + code.map { $0 == "." ? "·" : "–" }.joined()
        case .removedLetter(let c): "undo: removed letter \(c)"
        case .removedWord(let word): "undo: removed \"\(word)\""
        case .cancelledWord: "undo: the ball went back to the start"
        case .removedBeat(let symbol): "undo: took back the last beat (\(symbol))"
        case .nothing: "undo: nothing to undo"
        }
    }
}

extension BreathTalkEngine {
    /// What the UNDO command (`----`) is about to take back, for the screens: the composer does the taking.
    func undoPreview() -> UndoResult {
        if let letter = composer.currentWord.last { return .removedLetter(letter) }
        if let word = composer.sentence.last { return .removedWord(word) }
        return .nothing
    }

    /// Takes back the newest thing, if `breath` is the undo gesture and undo applies now. Nil when it isn't one: the
    /// breath then counts as usual. Morse: the letter being breathed, else the word's last letter, else the last word
    /// said. Game (started, outside reply rounds, where a long breath already cancels): the part-way word, else the
    /// last word said. Vocabulary learned from a word stays learned.
    func undo(_ symbol: Symbol, _ breath: BreathEvent) -> [EngineOutput]? {
        guard let gesture = config.undo else { return nil }
        let detector = pipeline.detector
        guard gesture.matches(symbol, breath, sigma: detector.sigma, uncappedThreshold: detector.uncappedThresholdHigh) else {
            return nil
        }
        switch config.mode {
        case .morse:
            // A hold that began before Morse resumed is dropped like any other breath from then, not taken as undo.
            guard morseEnabled, morseNotBefore.map({ breath.start >= $0 }) ?? true else { return nil }
            if !decoder.symbols.isEmpty {
                let code = String(decoder.symbols.map(\.kind.rawValue))
                clearDecoder()
                return [.undo(.clearedSymbols(code))]
            }
            if let letter = composer.undoLetter() { return [.undo(.removedLetter(letter))] }
            if let word = composer.undoWord() { return [.undo(.removedWord(word))] }
            return [.undo(.nothing)]
        case .game:
            guard game.started, game.replyMenu == nil else { return nil }
            // Cross-off takes back one beat at a time.
            if isCrossOff, let last = game.beats?.input.last, game.undoBeat(now: now) {
                return [.undo(.removedBeat(last.rawValue))]
            }
            if cancelGameWord() { return [.undo(.cancelledWord)] }
            if let word = composer.undoWord() { return [.undo(.removedWord(word))] + redeal() }
            return [.undo(.nothing)]
        }
    }
}
