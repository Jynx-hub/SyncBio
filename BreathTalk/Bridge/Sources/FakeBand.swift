#if DEBUG
import BreathCore
import BreathLink
import Foundation

/// A simulated Sensor Bio band plus the person wearing it, for end-to-end tests on the simulator (no Bluetooth there).
/// Debug builds only, and only when launched with `-fakeBand YES`.
///
/// It runs BreathCore's beat model (`SyntheticPhysiology`: heart rate follows lung volume) and turns the beats into the
/// band's streams (beat intervals, PPG with breathing's marks, once-a-second heart rate, SNR). Those go into the Game and
/// Conversation tabs at the same place the SDK's streams do (`BridgeModel.subscribe`), so detection, the start gate,
/// calibration and cross-off all run for real on the synthetic signal.
///
/// The simulated person breathes normally all the time, and deliberately when a test asks for it:
/// - `-fakeGameTarget <word>`: in the Game tab's cross-off, take the deep start breath, then breathe on the target's
///   B beats and keep breathing normally on its H beats.
/// - `-fakeReplyIndex <n>`: the same for reply card n (0-based) on the Conversation tab.
/// - Calibration: one big breath at each "big breath" step.
/// `-fakeSeed N` and `-fakeNoise X` (0 clean, 1 typical) vary the run.
@MainActor
final class FakeBand {
    struct Options {
        var seed: UInt64 = 1
        var noise = 1.0
        var gameTarget: String?
        var replyIndex: Int?

        /// From the launch arguments (UserDefaults' argument domain), or nil when the fake band is off.
        static func fromLaunch(_ defaults: UserDefaults = .standard) -> Options? {
            guard defaults.bool(forKey: "fakeBand") else { return nil }
            var options = Options()
            if let seed = defaults.object(forKey: "fakeSeed") as? Int ?? Int(defaults.string(forKey: "fakeSeed") ?? "") {
                options.seed = UInt64(max(1, seed))
            }
            if let noise = Double(defaults.string(forKey: "fakeNoise") ?? "") { options.noise = noise }
            options.gameTarget = defaults.string(forKey: "fakeGameTarget").flatMap { $0.isEmpty ? nil : $0 }
            if let index = Int(defaults.string(forKey: "fakeReplyIndex") ?? "") { options.replyIndex = index }
            return options
        }
    }

    static let step = SyntheticPhysiology.step
    /// When in a beat the simulated person breathes: a moment in, as a person does. At the very start the engine's
    /// look-back (0.5 s) would put the breath in the beat before.
    static let breathWindow = 0.2...0.5

    private let options: Options
    private let game: GameModel
    private let conversation: ConversationModel
    private var body: SyntheticPhysiology
    private var heartRate: BandHREmulator
    private var ppg: SyntheticPPG
    private var rng: SeededRandom
    private var timer: Timer?
    /// Band clock: epoch milliseconds of simulated time 0.
    private let epoch: Int64
    private var nextNormalBreath = 2.0
    /// When the last deliberate breath started (simulated seconds).
    private var lastDeliberate = -100.0
    /// Beats already acted on, so each beat gets one decision: "game:<round>:<beat>" / "reply:<exchange>:<cards>:<beat>".
    private var acted: Set<String> = []
    /// Code attempts per round: the open beat going back (a code no option has, or an undo) starts a new attempt, whose
    /// beats need deciding again. Keyed "game:<round>" / "reply:<exchange>:<cards>".
    private var attempts: [String: (attempt: Int, lastBeat: Int)] = [:]
    private(set) var deliberateBreaths = 0

    init(options: Options, game: GameModel, conversation: ConversationModel) {
        self.options = options
        self.game = game
        self.conversation = conversation
        var rng = SeededRandom(seed: options.seed)
        var config = SyntheticPhysiology.Config()
        config.noise = options.noise
        body = SyntheticPhysiology(config: config, rng: &rng)
        self.rng = rng
        heartRate = BandHREmulator(smoothingSeconds: config.hrSmoothingSeconds)
        var ppgConfig = SyntheticPPG.Config()
        ppgConfig.sampleRate = 25
        ppgConfig.pulsePerLitre = -0.06
        ppgConfig.baselinePerLitre = 0.15
        ppg = SyntheticPPG(config: ppgConfig, seed: options.seed)
        epoch = Int64(Date().timeIntervalSince1970 * 1000)
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.step, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: Steps

    /// Catches simulated time up with the wall clock. A timer on a busy main thread fires late, and a band clock that fell
    /// behind would put breaths in earlier beats than the app's clock does.
    private func tick() {
        let elapsed = Date().timeIntervalSince1970 - Double(epoch) / 1000
        var steps = 0
        while body.time + Self.step <= elapsed, steps < 40 {
            step()
            steps += 1
        }
    }

    private func step() {
        decide()
        ppg.lungVolume = body.volume
        for sample in body.advance(rng: &rng) {
            send(sample)
            if case .bbi = sample {
                for hr in heartRate.push(sample) { send(hr) }
                for wave in ppg.push(sample) { send(wave) }
            }
        }
    }

    private func send(_ sample: SensorSample) {
        let message: BridgeMessage
        switch sample {
        case .bbi(let time, let ms): message = .bbi(t: stamp(time), ms: Int(ms.rounded()))
        case .ppg(let time, let value): message = .ppg(t: stamp(time), value: value)
        case .snr(let time, let db): message = .snr(t: stamp(time) / 1000, db: db)
        case .hr(let time, let bpm): message = .hr(t: stamp(time) / 1000, bpm: Int(bpm.rounded()))
        }
        game.band(message)
        conversation.band(message)
    }

    private func stamp(_ time: Double) -> Int64 { epoch + Int64((time * 1000).rounded()) }

    // MARK: The simulated person

    private var time: Double { body.time }
    /// A deliberate breath is still filling or has not yet settled back.
    private var recovering: Bool { time - lastDeliberate < 9 }

    /// Both tabs read the one band, so the simulated person works on one thing at a time: calibration, then an open reply
    /// round, then the game until the target word has been said.
    private func decide() {
        if let calibration = game.calibration {
            if case .big(let index, _) = calibration.phase, act("cal:\(index)") { breatheDeliberately() }
        } else if let index = options.replyIndex, conversation.crossPickable {
            pickReply(index)
        } else if let target = options.gameTarget,
                  !game.said.contains(where: { $0.caseInsensitiveCompare(target) == .orderedSame }) {
            playGame(target)
        }
        breatheNormallyIfDue()
    }

    private func playGame(_ target: String) {
        guard game.input == .band, !game.settling else { return }
        if game.waitingForStart {
            if !recovering, act("game-start:\(Int(time / 12))") { breatheDeliberately() }
            return
        }
        guard let beat = game.beat, let fraction = game.beatFraction, Self.breathWindow.contains(fraction),
              let choice = game.choices.first(where: { $0.text.caseInsensitiveCompare(target) == .orderedSame })
        else { return }
        let code = choice.pattern.map { BeatSymbol.symbol(for: $0, inhaleExhale: false) }
        // The open beat, not the beats judged so far: a verdict lands a beat late while the reader waits on a forming
        // breath.
        guard code.indices.contains(beat), act("game:\(game.roundSerial):\(attempt("game:\(game.roundSerial)", beat)):\(beat)") else { return }
        if code[beat] == .breath { breatheDeliberately() }
    }

    private func pickReply(_ index: Int) {
        // Card n as the screen lists it (the server's order); its code is keyed by slot.
        guard let cross = conversation.cross, !cross.settling,
              let cards = conversation.exchange?.cards, cards.indices.contains(index),
              let assignment = conversation.crossCodes.first(where: { $0.slot == cards[index].slot })
        else { return }
        // A round, not just an exchange: AI cards replacing the rule cards keep the exchange but start a new round with
        // new codes, and its beats need deciding afresh.
        let exchange = (conversation.exchange?.exchangeID ?? "?") + ":"
            + conversation.crossCodes.map { "\($0.slot)=\($0.text)" }.joined(separator: "|")
        if !cross.started {
            if !recovering, act("reply-start:\(exchange):\(Int(time / 12))") { breatheDeliberately() }
            return
        }
        guard let beat = cross.beat, let fraction = cross.beatFraction, Self.breathWindow.contains(fraction) else { return }
        let code = assignment.code
        guard code.indices.contains(beat), act("reply:\(exchange):\(attempt("reply:\(exchange)", beat)):\(beat)") else { return }
        if code[beat] == .breath { breatheDeliberately() }
    }

    /// True the first time `key` is seen.
    private func act(_ key: String) -> Bool { acted.insert(key).inserted }

    /// The attempt `beat` belongs to in `round`.
    private func attempt(_ round: String, _ beat: Int) -> Int {
        var entry = attempts[round] ?? (0, beat)
        if beat < entry.lastBeat { entry.attempt += 1 }
        entry.lastBeat = beat
        attempts[round] = entry
        return entry.attempt
    }

    /// A big, slow, deliberate breath: about 3 L over 2 s, the kind cross-off counts as B.
    private func breatheDeliberately() {
        body.startBreath(inhale: 2.0, depth: 3.2, deliberate: true)
        lastDeliberate = time
        deliberateBreaths += 1
        nextNormalBreath = time + 7
    }

    /// Quiet breathing between: about 0.4 L every 4 s or so, never on top of a deliberate breath.
    private func breatheNormallyIfDue() {
        guard time >= nextNormalBreath else { return }
        if body.isInhaling || time - lastDeliberate < 6 {
            nextNormalBreath = time + 1
            return
        }
        body.startBreath(inhale: 1.4, depth: 0.4, deliberate: false)
        nextNormalBreath = time + 3.6 + Double.random(in: 0...1.2, using: &rng)
    }
}
#endif
