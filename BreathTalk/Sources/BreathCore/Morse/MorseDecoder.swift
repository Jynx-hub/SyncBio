import Foundation

public enum DecoderOutput: Sendable, Equatable {
    /// A letter, plus the other letters its uncertain breaths could also have been (fewest flips first).
    case letter(Character, alternates: [Character] = [])
    case command(Command)
    /// SOS breathed as one run of nine.
    case sos
    /// A run of breaths that is no letter or command, even with uncertain breaths flipped.
    case invalid(String)
    /// The word gap passed after at least one letter.
    case wordGap
    /// Nothing breathed for a long while; the sentence is over.
    case idle
}

/// Groups dots and dashes into letters by the pauses between them.
/// Gaps count from the end of the last breath, and wait while a new breath may be forming.
public struct MorseDecoder: Sendable {
    public struct Config: Sendable {
        /// Quiet time after "ready" that closes a letter.
        public var letterGap: Double
        /// Quiet time that closes a word.
        public var wordGap: Double
        /// Quiet time that closes a word that is a phrase shortcut ("W"), speaking the phrase. Longer than `wordGap` where
        /// breaths show up late, so a next breath started inside the promised window still keeps spelling.
        public var phraseGap: Double
        /// How long after it starts a breath can take to show up. A breath must start this long before the phrase gap
        /// ends to cancel the phrase; the screen shows that window.
        public var breathLag: Double
        /// Quiet time that ends the sentence.
        public var idleAfter = 30.0
        /// At most this many uncertain breaths are flipped at once when looking for a valid letter.
        public var maxFlips = 3

        public init(letterGap: Double, wordGap: Double, phraseGap: Double? = nil, breathLag: Double = 0) {
            self.letterGap = letterGap
            self.wordGap = wordGap
            self.phraseGap = max(wordGap, phraseGap ?? wordGap)
            self.breathLag = breathLag
        }

        /// Breaths found in heart rate. A slow dash crosses the detector's threshold up to ~4.5 s after it starts (heart
        /// lag, filter delay, waiting for the next beat), so the plan's 5 s / 10 s don't fit:
        /// - letter gap 7 s: "ready", ~1 s to react, ~4.5 s to show, with margin;
        /// - word gap 16 s: the letter shows at 7 s, then ~1 s to react, up to ~3 s to finish a normal breath, ~4.5 s.
        /// - phrase gap 19 s: the phrase is spoken ~12 s after the letter shows, and a breath started up to ~7 s after it
        ///   still shows up in time to keep spelling (at 16 s, one started ~6 s after the letter could lose).
        public static let heartRate = Config(letterGap: 7, wordGap: 16, phraseGap: 19, breathLag: 4.5)

        /// Breaths found in the band's once-a-second heart rate, which the band averages over a few seconds: each breath
        /// shows up to ~4 s later than on beats, so the next breath of a letter needs longer before the gap closes. 12 s
        /// keeps letters whole with 4 s of averaging in synthetic runs; 10 s split them.
        /// The phrase gap allows for ~4 s more lag, and stays under `idleAfter`.
        public static let perSecondHeartRate = Config(letterGap: 12, wordGap: 24, phraseGap: 28, breathLag: 8.5)

        /// Breaths timed directly (spacebar): no detection lag, so the plan's 5 s / 10 s.
        public static let direct = Config(letterGap: 5, wordGap: 10)
    }

    /// Changes take effect at the next tick (the engine switches gaps when the heart-rate source changes).
    public var config: Config
    public private(set) var symbols: [Symbol] = []
    public private(set) var lastBreathEnd: Double?
    private var wordOpen = false
    private var idleSent = true

    public init(config: Config = .heartRate) {
        self.config = config
    }

    public mutating func receive(_ symbol: Symbol, at time: Double) {
        symbols.append(symbol)
        lastBreathEnd = max(lastBreathEnd ?? time, time)
        idleSent = false
    }

    /// Seconds until the open letter closes, or nil when no letter is open.
    public func letterGapRemaining(now: Double) -> Double? {
        guard !symbols.isEmpty, let last = lastBreathEnd else { return nil }
        return max(0, config.letterGap - (now - last))
    }

    /// Seconds until the word gap, or nil when no word is open. `holdForPhrase`: the word so far is a phrase shortcut.
    public func wordGapRemaining(now: Double, holdForPhrase: Bool = false) -> Double? {
        guard wordOpen || !symbols.isEmpty, let last = lastBreathEnd else { return nil }
        return max(0, gap(holdForPhrase) - (now - last))
    }

    /// The word gap to wait for: longer when the word so far is a phrase shortcut.
    public func gap(_ holdForPhrase: Bool) -> Double { holdForPhrase ? config.phraseGap : config.wordGap }

    /// A letter is reported on its own: the caller adds it to the word, then ticks again, so whether the word is now a
    /// phrase shortcut (`holdForPhrase`) is known before the word gap is checked.
    public mutating func tick(now: Double, pending: Bool, holdForPhrase: Bool = false) -> [DecoderOutput] {
        guard let last = lastBreathEnd, !pending else { return [] }
        let quiet = now - last
        var out: [DecoderOutput] = []
        if !symbols.isEmpty, quiet >= config.letterGap {
            let resolved = Self.resolve(symbols, maxFlips: config.maxFlips)
            symbols = []
            if case .letter = resolved {
                wordOpen = true
                return [resolved]
            }
            out.append(resolved)
        }
        if symbols.isEmpty, wordOpen, quiet >= gap(holdForPhrase) {
            wordOpen = false
            out.append(.wordGap)
        }
        if symbols.isEmpty, !wordOpen, !idleSent, quiet >= config.idleAfter {
            idleSent = true
            out.append(.idle)
        }
        return out
    }

    /// The breaths as typed, or if that isn't valid the fewest flips of uncertain breaths that make it valid.
    /// A letter also carries the other letters reachable by flipping, so the word model can pick the one that fits.
    public static func resolve(_ symbols: [Symbol], maxFlips: Int = 3) -> DecoderOutput {
        let typed = String(symbols.map { $0.kind.rawValue })
        var readings = [typed]
        // A letter is at most 9 breaths (SOS), so every combination of up to `maxFlips` flips is cheap to try.
        let uncertain = Array(symbols.indices.filter { symbols[$0].uncertain }.prefix(12))
        if !uncertain.isEmpty {
            let masks = (1..<(1 << uncertain.count))
                .filter { $0.nonzeroBitCount <= maxFlips }
                .sorted { $0.nonzeroBitCount < $1.nonzeroBitCount }
            for mask in masks {
                var kinds = symbols.map(\.kind)
                for (bit, index) in uncertain.enumerated() where mask & (1 << bit) != 0 {
                    kinds[index] = kinds[index].flipped
                }
                readings.append(String(kinds.map(\.rawValue)))
            }
        }
        let valid = readings.compactMap(lookup)
        guard let best = valid.first else { return .invalid(typed) }
        guard case .letter(let letter, _) = best else { return best }
        var alternates: [Character] = []
        for case .letter(let other, _) in valid.dropFirst() where other != letter && !alternates.contains(other) {
            alternates.append(other)
        }
        return .letter(letter, alternates: alternates)
    }

    public static func lookup(_ code: String) -> DecoderOutput? {
        if code == MorseTable.sos { return .sos }
        if let command = Command(rawValue: code) { return .command(command) }
        if let letter = MorseTable.letters[code] { return .letter(letter) }
        return nil
    }
}
