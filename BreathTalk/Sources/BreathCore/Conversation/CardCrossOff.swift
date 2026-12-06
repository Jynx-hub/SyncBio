import Foundation

/// The Conversation tab's reply cards on breath / hold codes: each card gets a code of beats (B = breathe, H = hold)
/// and the cross-off game picks one the way the Game tab does.
///
/// Up to four cards take the same 2-beat codes as the Game tab, in card order: 1st B·B, 2nd B·H, 3rd H·B, 4th H·H
/// (sitting still picks the 4th, once the round has started). Two cards use one beat (B, H); a single card is B. A
/// fifth card and beyond are left off (the reply server never sends more than four), and a card whose text repeats an
/// earlier one (ignoring case and spaces) takes no code of its own.
public enum CardCodes {
    public static let maxCards = 4

    public struct Assignment: Sendable, Equatable, Identifiable {
        public let slot: Int
        public let text: String
        public let code: [BeatSymbol]
        public var id: Int { slot }
        /// "B·H"
        public var label: String { code.map(\.rawValue).joined(separator: "·") }
    }

    public static func assign(_ cards: [ConversationCard]) -> [Assignment] {
        var seen = Set<String>()
        var unique: [(slot: Int, text: String)] = []
        for card in cards.sorted(by: { $0.slot < $1.slot }) {
            let text = card.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, seen.insert(text.lowercased()).inserted else { continue }
            unique.append((card.slot, text))
            if unique.count == maxCards { break }
        }
        let codes = CrossOffCodes.assign(count: unique.count)
        return zip(unique, codes).map { Assignment(slot: $0.slot, text: $0.text, code: $1) }
    }
}

/// One cross-off round over a set of reply cards, running the same `BreathTalkEngine` the Game tab runs (PPG, threshold
/// cap 4, weak coverage 0.3, no hold, 7 s beats, big-breaths-only filter) with the cards as the only options.
/// It stops at the first pick: `pickedSlot` is the card's slot, and the caller says it.
public final class CardCrossOff {
    /// What a screen shows, copied from the engine.
    public struct State: Sendable, Equatable {
        public var started: Bool
        public var settling: Bool
        /// While waiting for the start: how big the breath now is toward one that starts it (0…1).
        public var startDepth: Double?
        /// The code beat open now (from 0), the beats a code takes, how far through the open beat (0…1), and whether
        /// the beat is holding for a breath that may be forming.
        public var beat: Int?
        public var beatCount: Int
        public var beatFraction: Double?
        public var holding: Bool
        /// What the beats judged so far read.
        public var inputs: [BeatSymbol]
        /// Slots still in play (not crossed off).
        public var live: Set<Int>
        /// Slots a B in the breath forming now would keep, and the beat it is being read for.
        public var reading: Set<Int>
        public var readingBeat: Int?
        public var signalWarning: String?
    }

    /// What one event changed.
    public struct Update: Sendable, Equatable {
        public var picked: CardCodes.Assignment?
        /// A line for the screen, if the event says something.
        public var message: String?
    }

    public let assignments: [CardCodes.Assignment]
    public private(set) var engine: BreathTalkEngine
    public private(set) var pickedSlot: Int?

    /// Beats a code takes for `count` cards (1 for one or two cards, 2 for three or four).
    public static func beats(for count: Int) -> Int { CrossOffCodes.beats(for: count) }

    /// The Game tab's cross-off detection, with `beats` beats a round. The band's pipeline made with this config
    /// (`makePipeline`) is the one to keep settled in the background and hand to `init`.
    public static func config(beats: Int = 2, minPeak: Double = CrossOffOptions.defaultMinPeak) -> BreathTalkEngine.Config {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        CrossOffOptions.applyPhoneBandDetection(to: &config)
        config.game = WaveGame.Config(breathsPerWord: max(1, beats), challenge: false, seed: 1)
        config.game.select = .crossoff
        config.gameTiming.beatSeconds = CrossOffOptions.phoneBeatSeconds
        config.perSecondHRGameTiming.beatSeconds = CrossOffOptions.phoneBeatSeconds
        config.crossOffMinPeak = minPeak
        return config
    }

    public static func makePipeline(minPeak: Double = CrossOffOptions.defaultMinPeak) -> BreathPipeline {
        BreathTalkEngine.makePipeline(config: config(minPeak: minPeak))
    }

    /// Nil with no cards. `pipeline` carries on a settled band pipeline (made by `makePipeline`).
    public init?(cards: [ConversationCard], minPeak: Double = CrossOffOptions.defaultMinPeak, pipeline: BreathPipeline? = nil) {
        let assignments = CardCodes.assign(cards)
        guard !assignments.isEmpty else { return nil }
        self.assignments = assignments
        engine = BreathTalkEngine(config: Self.config(beats: Self.beats(for: assignments.count), minPeak: minPeak),
                                  composer: Composer(store: InMemoryVocabularyStore()), pipeline: pipeline)
        engine.suggestedOptions = assignments.map(\.text)
        engine.suggestedOnly = true
    }

    /// Whether `cards` would get the same codes on the same texts (so a poll that changed nothing keeps the round).
    public func sameCards(as cards: [ConversationCard]) -> Bool {
        CardCodes.assign(cards).map { [$0.slot.description, $0.text] } == assignments.map { [$0.slot.description, $0.text] }
    }

    /// A band or tick event. Nothing happens once a card has been picked.
    @discardableResult
    public func handle(_ event: SourceEvent) -> Update {
        guard pickedSlot == nil else { return Update() }
        return update(engine.handle(event))
    }

    /// The Go button: starts the round without a big breath.
    @discardableResult
    public func go() -> Update {
        guard pickedSlot == nil else { return Update() }
        return update(engine.start())
    }

    /// Clears the beats and starts the round's first beat again (the cards stay).
    @discardableResult
    public func reset() -> Update {
        guard pickedSlot == nil else { return Update() }
        return update(engine.resetCrossOff())
    }

    public var state: State {
        let game = engine.game
        let round = game.crossOff
        let slots = assignments.map(\.slot)
        func slot(_ index: Int) -> Int? { slots.indices.contains(index) ? slots[index] : nil }
        return State(started: game.started, settling: engine.isSettling, startDepth: engine.startDepth,
                     beat: game.currentBeat, beatCount: round?.needed ?? game.choices.first?.pattern.count ?? 2,
                     beatFraction: game.beatFraction(now: engine.now), holding: round?.clock.heldAt != nil,
                     inputs: round?.input ?? [], live: Set(game.remaining.compactMap(slot)),
                     reading: Set((engine.crossOffReading ?? []).compactMap(slot)), readingBeat: engine.crossOffReadingBeat,
                     signalWarning: engine.signalWarning)
    }

    /// Seconds left in the open beat, for the ring.
    public func beatRemaining() -> Double? { engine.game.beatRemaining(now: engine.now) }

    private func update(_ outputs: [EngineOutput]) -> Update {
        var update = Update()
        for output in outputs {
            switch output {
            case .game(.picked(let choice, _)):
                guard pickedSlot == nil, let match = assignments.first(where: { $0.text == choice.text }) else { continue }
                pickedSlot = match.slot
                update.picked = match
                update.message = "“\(match.text)” (\(match.label))"
            case .game(let event):
                guard pickedSlot == nil, let text = describe(event) else { continue }
                update.message = text
            case .signal(let notice) where notice != .heldBreath:
                update.message = notice.text.prefix(1).uppercased() + notice.text.dropFirst()
            default:
                break
            }
        }
        return update
    }

    private func describe(_ event: GameEvent) -> String? {
        switch event {
        case .started where !engine.isSettling:
            return "Started: each beat, breathe (B) or hold (H)"
        case .started:
            return "Started: breaths count once the band settles"
        case .notStarted:
            return "Not started: press Go, or take one big breath"
        case .stopped:
            return "No breaths for a while: press Go, or one big breath, to start"
        case .step:
            guard let verdict = engine.game.verdicts.last else { return nil }
            let crossed = verdict.crossedOff.isEmpty ? "" : " · crossed off \(verdict.crossedOff.joined(separator: ", "))"
            return "Beat \(verdict.beat + 1): \(verdict.symbol == .breath ? "breath" : verdict.symbol == .hold ? "hold" : "unclear")\(crossed)"
        case .reset:
            return "No card has that code: back to the first beat"
        default:
            return nil
        }
    }
}
