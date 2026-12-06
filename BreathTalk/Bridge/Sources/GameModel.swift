import AVFoundation
import Foundation
import Observation
import BreathCore
import BreathLink

/// The wave game on the phone (the Game tab). It runs its own engine, so it needs no Mac: on the band's streams, the
/// same ones the Bridge forwards, or on a hold-to-breathe button for trying it without a band.
@MainActor @Observable
final class GameModel {
    enum Input: String, CaseIterable, Identifiable {
        case hold = "Hold to breathe"
        case band = "Band"
        var id: String { rawValue }
    }

    /// A countdown for the ring at the top.
    struct Countdown: Equatable {
        var label: String
        var seconds: Double
        var total: Double
        var fraction: Double { total > 0 ? min(1, max(0, seconds / total)) : 0 }
    }

    var input: Input = .hold {
        didSet { if input != oldValue { restart() } }
    }
    /// One word per round is the target, and picks are scored. Practice never changes the saved vocabulary.
    var challenge = false {
        didSet { if challenge != oldValue { restart() } }
    }
    /// 8 words a round (3 breaths each) instead of 4 (2 breaths each).
    var eightWords = false {
        didSet { if eightWords != oldValue { restart() } }
    }
    /// Buzzes the band when a word is picked (set by the Bridge, which holds the band).
    @ObservationIgnored var buzzBand: () -> Void = {}
    /// Lights and pulses the band once it has settled, to say "start" (set by the Bridge).
    @ObservationIgnored var cueBandStart: () -> Void = {}

    // What the screen shows, copied from the engine after every event.
    private(set) var choices: [WaveChoice] = []
    private(set) var remaining: Set<Int> = []
    /// When each ruled-out line dropped out, so it can fade instead of going dim at once.
    private(set) var eliminatedAt: [Int: Date] = [:]
    /// Goes up with every new set of words on screen, so the ball can jump back to the start instead of gliding there.
    private(set) var roundSerial = 0
    private(set) var target: Int?
    private(set) var ball = WaveGame.Ball(segment: 0)
    private(set) var said: [String] = []
    private(set) var score = WaveGame.Score()
    private(set) var countdown: Countdown?
    private(set) var message = "Breathe the line of the word you want"
    /// The last breath counted at its peak and heart rate is still falling: the next breath should wait.
    private(set) var relaxing = false
    private(set) var heartRate: Double?
    /// Seconds held so far, while the hold button is down.
    private(set) var held: Double?
    private(set) var bandSamples = 0
    /// When the band settled and the start was cued, so the screen can flash it too.
    private(set) var cuedAt: Date?

    @ObservationIgnored private var engine: BreathTalkEngine
    @ObservationIgnored private var session = LiveSession()
    @ObservationIgnored private let clock = ContinuousClock()
    @ObservationIgnored private let started: ContinuousClock.Instant
    @ObservationIgnored private var heldSince: Double?
    @ObservationIgnored private let speech = AVSpeechSynthesizer()
    #if os(iOS)
    @ObservationIgnored private let speechSession = SpeechSession()
    #endif
    @ObservationIgnored private let store = JSONVocabularyStore(url: JSONVocabularyStore.defaultURL())

    init() {
        started = clock.now
        engine = Self.makeEngine(input: .hold, challenge: false, eightWords: false, store: store)
        #if os(iOS)
        speech.delegate = speechSession
        #endif
        refresh()
    }

    private var now: Double { (clock.now - started) / .seconds(1) }

    /// Seconds a breath can be held before it counts as long.
    var longFrom: Double { engine.config.timedClassifier.cutoff }

    private static func makeEngine(input: Input, challenge: Bool, eightWords: Bool, store: JSONVocabularyStore) -> BreathTalkEngine {
        var config = input == .hold ? BreathTalkEngine.Config.directInput : BreathTalkEngine.Config()
        config.mode = .game
        config.game = WaveGame.Config(breathsPerWord: eightWords ? 3 : 2, challenge: challenge,
                                      seed: UInt64(Date().timeIntervalSince1970))
        let vocabulary: VocabularyStore = challenge ? InMemoryVocabularyStore(store.load()) : store
        return BreathTalkEngine(config: config, composer: Composer(store: vocabulary))
    }

    /// A fresh game with the current settings (the detector settles again on band input).
    func restart() {
        // Learn from the sentence in progress before it's dropped (a sentence said twice becomes a phrase).
        engine.composer.endSentence()
        engine = Self.makeEngine(input: input, challenge: challenge, eightWords: eightWords, store: store)
        session = LiveSession()
        heldSince = nil
        cuedAt = nil
        message = input == .band ? "Breathe normally while the band settles" : "Hold for each breath: short, or long"
        handle(.tick(now))
    }

    /// Ticks the game's timers while the tab is on screen.
    func run() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
            handle(.tick(now))
        }
    }

    /// A band sample (main queue), the same message the Bridge forwards to the Mac.
    func band(_ message: BridgeMessage) {
        guard input == .band else { return }
        bandSamples += 1
        for event in session.receive(message, at: now) { handle(event) }
    }

    func pressBegan() {
        guard input == .hold, heldSince == nil else { return }
        heldSince = now
        handle(.activity(true, at: now))
    }

    func pressEnded() {
        guard let start = heldSince else { return }
        heldSince = nil
        handle(.breath(.direct(start: start, end: max(now, start + 0.05))))
    }

    /// The press was taken away (a tab switch, Control Center, a call): drop the inhale instead of counting it.
    func cancelPress() {
        guard heldSince != nil else { return }
        heldSince = nil
        message = "Breath cancelled"
        handle(.activity(false, at: now))
    }

    private func handle(_ event: SourceEvent) {
        for output in engine.handle(event) {
            switch output {
            case .effect(.speak(let text)): speak(text)
            case .effect(.buzz): buzzBand()
            case .effect(.cueStart):
                cueBandStart()
                cuedAt = Date()
                message = "Go: breathe the line of the word you want"
            case .game(let event):
                if case .round = event {
                    roundSerial += 1
                    eliminatedAt = [:]
                }
                if let text = Self.describe(event) { message = text }
            case .signalChanged(let signal): message = "Reading breaths from \(signal.rawValue)"
            case .symbol, .decoded: break
            }
        }
        refresh()
    }

    private func refresh() {
        let game = engine.game
        choices = game.choices
        let live = Set(game.remaining)
        if live != remaining {
            let now = Date()
            for index in remaining.subtracting(live) { eliminatedAt[index] = now }
            // The ball went back to the start: its lines are live again.
            for index in live { eliminatedAt[index] = nil }
            remaining = live
        }
        target = game.target
        ball = engine.ball
        said = engine.composer.sentence
        score = game.score
        heartRate = engine.pipeline.heartRate
        held = heldSince.map { now - $0 }
        relaxing = engine.isRelaxing
        let detector = engine.pipeline.detector
        if engine.isSettling {
            let total = detector.config.settleSeconds
            countdown = Countdown(label: "settling", seconds: total * (1 - detector.settleProgress), total: total)
        } else if let left = game.stepRemaining(now: engine.now) {
            countdown = Countdown(label: "next breath", seconds: left, total: game.timing.stepTimeout)
        } else if let left = game.refreshRemaining(now: engine.now) {
            countdown = Countdown(label: "new words", seconds: left, total: game.timing.refreshAfter)
        } else {
            countdown = nil
        }
    }

    private static func describe(_ event: GameEvent) -> String? {
        switch event {
        case .round(_, let page, _):
            return page > 0 ? "New words" : nil
        case .step(let symbol, let remaining):
            let kind = symbol.kind == .dot ? "Short breath" : "Long breath"
            return kind + (symbol.uncertain ? " (unsure)" : "") + " · \(remaining.count) left"
        case .picked(let choice, let hit):
            return "“\(choice.text)”" + (hit == true ? "  ✓ target" : hit == false ? "  ✗ not the target" : "")
        case .reset:
            return "No next breath: back to the start"
        case .idle:
            return "Sentence over"
        }
    }

    private func speak(_ text: String) {
        #if os(iOS)
        // Playback, so the ring/silent switch doesn't mute the voice.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        speech.speak(AVSpeechUtterance(string: text))
    }
}

#if os(iOS)
/// Lets other apps' audio come back up once the voice has finished.
private final class SpeechSession: NSObject, AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { release(synthesizer) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { release(synthesizer) }

    private func release(_ synthesizer: AVSpeechSynthesizer) {
        guard !synthesizer.isSpeaking else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
#endif
