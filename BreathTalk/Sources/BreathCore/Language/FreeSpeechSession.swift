import Foundation

/// Adapter for the existing BreathCore vocabulary, classifier, wave display and timing.
/// The host must use one communication route at a time and deliver events on the main actor.
/// Never send these wave choices to WaveGame.receive: it speaks picks immediately.
@MainActor public final class FreeSpeechSession {
    public struct Instruction: Equatable, Sendable {
        public let word: String
        public let permanentCode: String?
        /// Standard Morse letters separated by spaces; not a permanent dictionary code.
        public let morseCode: String?
        public var breathingInstruction: String? {
            permanentCode.map { $0.map { $0 == "." ? "short" : "long" }.joined(separator: " · ") }
        }
    }
    public enum Outcome: Equatable, Sendable {
        case ignored, reset, disarmed, composition(FreeSpeechComposer.Event)
    }
    public private(set) var composer: FreeSpeechComposer
    public private(set) var vocabulary: Vocabulary
    public private(set) var saveError: String?
    private let store: VocabularyStore?
    private let clock: () -> Date
    private var timing: WaveGame.Timing
    private var lastClock: Double?
    private var armedAt: Double?
    private var lastActivity: Double?
    private var lastStep: Double?
    private var lastSequence: UInt64?
    private var lastCapture: Double?

    /// Memory-only by default. A host may explicitly opt in to a dedicated vocabulary store.
    public init(dictionary: BreathDictionary = BreathDictionary(), store: VocabularyStore? = nil,
                timing: WaveGame.Timing = .heartRate, clock: @escaping () -> Date = Date.init) {
        self.composer = FreeSpeechComposer(dictionary: dictionary)
        self.store = store
        self.timing = timing
        self.clock = clock
        vocabulary = Vocabulary(data: store?.load() ?? .seed())
        refreshPersonalization()
    }
    public var waveChoices: [WaveChoice] {
        composer.cards.map { WaveChoice(text: $0.label, isPhrase: false, pattern: $0.code.compactMap(SymbolKind.init(rawValue:))) }
    }
    public var remaining: [Int] {
        composer.cards.indices.filter { composer.cards[$0].code.hasPrefix(composer.pattern) }
    }
    public func instruction(for word: String) -> Instruction {
        let normalized = word.lowercased()
        let morse = !normalized.isEmpty && normalized.allSatisfy { "abcdefghijklmnopqrstuvwxyz0123456789".contains($0) }
            ? MorseTable.encode(normalized) : nil
        return Instruction(word: normalized, permanentCode: composer.dictionary.lookup(normalized)?.code, morseCode: morse)
    }
    public func search(_ prefix: String) -> [Instruction] {
        composer.searchWords(prefix).map { instruction(for: $0) }
    }

    /// The caller must confirm the previous mode is drained and the input is ready.
    /// The intentional start gesture is consumed by the caller, never fed as a symbol.
    @discardableResult public func arm(at now: Double, cleanBoundary: Bool, signalReady: Bool) -> Bool {
        guard validClock(now), !composer.armed, cleanBoundary, signalReady else { return false }
        armedAt = now; lastActivity = now; lastStep = nil; lastCapture = nil
        refreshPersonalization()
        composer.start()
        return true
    }
    /// Preserve the draft, abandon any pending code, and require another intentional start.
    public func stop() {
        composer.stop()
        armedAt = nil; lastActivity = nil; lastStep = nil; lastCapture = nil
        refreshPersonalization()
    }
    /// Source switching changes latency assumptions. Re-arm at a clean boundary instead of replaying input.
    public func changeTiming(_ timing: WaveGame.Timing) {
        stop()
        self.timing = timing
    }
    /// Tick even during quiet periods. Like Word Waves, a forming breath holds the step timer;
    /// the independent idle deadline still disarms the session. A lost/weak source disarms immediately.
    @discardableResult public func tick(at now: Double, signalOK: Bool, pending: Bool = false) -> Outcome {
        guard validClock(now), composer.armed else { return .ignored }
        guard signalOK, let activity = lastActivity, now - activity < timing.idleAfter else {
            stop(); return .disarmed
        }
        if let step = lastStep {
            if pending { lastStep = now }
            else if now - step >= timing.stepTimeout {
                composer.resetInput(); lastStep = nil; return .reset
            }
        }
        return .ignored
    }
    /// Times are on one monotonic host clock; capturedAt is when the classified event was produced.
    /// sequence must increase across mode changes. Do not derive reliability from the class alone.
    public func receive(_ symbol: Symbol, sequence: UInt64, capturedAt: Double, now: Double, signalOK: Bool) -> Outcome {
        let timer = tick(at: now, signalOK: signalOK)
        guard timer == .ignored else { return timer }
        guard composer.armed, lastClock == now, let start = armedAt,
              capturedAt.isFinite, capturedAt > start, capturedAt <= now,
              now - capturedAt <= timing.stepTimeout,
              lastCapture.map({ capturedAt >= $0 }) ?? true,
              lastSequence.map({ sequence > $0 }) ?? true else { return .ignored }
        lastSequence = sequence; lastCapture = capturedAt
        let before = composer.words
        let event = composer.feed(symbol.kind.rawValue, reliable: !symbol.uncertain)
        if !symbol.uncertain { lastActivity = now }
        lastStep = composer.pattern.isEmpty && composer.candidate == nil ? nil : now
        if case .spoken = event {
            // Learn only from the explicitly confirmed utterance, not draft, undo, search or preview.
            var previous: String?
            let date = clock()
            for word in before {
                vocabulary.learnWord(word, previous: previous, now: date)
                previous = word
            }
            if let store {
                do { try store.save(vocabulary.data); saveError = nil }
                catch { saveError = error.localizedDescription }
            }
            refreshPersonalization()
        } else if before != composer.words {
            refreshPersonalization()
        }
        return .composition(event)
    }
    private func validClock(_ now: Double) -> Bool {
        guard now.isFinite, lastClock.map({ now >= $0 }) ?? true else { return false }
        lastClock = now
        return true
    }
    private func refreshPersonalization() {
        let previous = composer.words.last?.lowercased()
        let ranked = vocabulary.choices(after: previous, now: clock()).filter { !$0.isPhrase }
        let known = ranked.map(\.text)
        let preferred: [String]
        if let previous {
            let pairs = vocabulary.data.bigrams[previous] ?? [:]
            preferred = ranked.filter { (pairs[$0.text.lowercased()] ?? 0) > 0 }.map(\.text)
        } else {
            preferred = ranked.filter { $0.lastUsed != nil }.map(\.text)
        }
        composer.personalize(preferred: preferred, known: known)
    }
}
