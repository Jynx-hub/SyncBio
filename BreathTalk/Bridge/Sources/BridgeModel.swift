import Combine
import Foundation
import Observation
import BreathCore
import BreathLink
import SensorBioSDK
#if canImport(UIKit)
import UIKit
#endif

/// Everything the bridge does: find the Mac, sign in to the SDK with a token the Mac mints, pair the band, run a
/// recording so the band streams, forward `bbi`/`ppg`/`snr`/`hr`/`rr` to the Mac, and buzz the band when the Mac asks.
@MainActor @Observable
final class BridgeModel {
    enum Mode: String, CaseIterable, Identifiable {
        /// Open-ended `recordActivity`. Tried first.
        case activity
        /// `recordMeditation` for up to an hour, in case the band only streams beats in a meditation.
        case meditation
        /// `startCoherence` for up to an hour: an activity recording that runs the coherence library on live beats.
        /// Offered only while the org has it (`isCoherenceAvailable`).
        case coherence
        /// `recordDetailedBiometrics` for up to an hour.
        case detailed
        var id: String { rawValue }
    }

    /// Where the app stands, from SwiftUI's scene phase.
    enum AppPhase: String {
        case active, inactive, background
    }

    // The Mac
    private(set) var macState = "Looking for the Mac…"
    private(set) var macConnected = false
    /// Optional fixed address ("192.168.1.20" or "192.168.1.20:7468") for networks that block Bonjour.
    var macAddress: String {
        didSet { UserDefaults.standard.set(macAddress, forKey: "macAddress") }
    }
    /// The 6-digit code `breathtalk live` shows. The Mac ignores a phone without it.
    var linkCode: String {
        didSet { UserDefaults.standard.set(linkCode, forKey: "linkCode") }
    }

    // The SDK session
    private(set) var signedIn = false
    private(set) var signingIn = false

    // The band
    private(set) var pairing: SB_PairingState?
    private(set) var haveDevice = false
    private(set) var connected = false
    private(set) var deviceName: String?
    private(set) var battery: Int?
    private(set) var worn: Bool?

    // Streaming
    var mode: Mode = .activity
    private(set) var coherenceAvailable = false
    private(set) var streaming = false
    /// When the app last went to the background mid-stream: iOS suspends the link to the Mac, so the stream has a gap.
    private(set) var backgroundedWhileStreaming: Date?
    private(set) var stats = StreamStats()
    var buzzIntensity: Int {
        didSet { UserDefaults.standard.set(buzzIntensity, forKey: "buzzIntensity") }
    }
    private(set) var log: [String] = []

    /// The Mac's phrase board, sent when the phone links; empty until then (or from an older Mac).
    private(set) var board: [BoardPhrase] = []
    /// What SOS speaks, from the same message.
    private(set) var emergency = ""
    /// What the Mac is spelling now, and any phrase countdown. Shown as sent; the phone keeps no timer of its own.
    private(set) var screen: ScreenState?
    /// The countdown's starting seconds, for the ring (the first `speaksIn` seen for the highlighted phrase).
    private(set) var countdownFrom: Int?

    /// The Game tab's wave game, on the same band streams the Mac gets (or the hold button).
    let game = GameModel()
    /// The Conversation tab: record the caregiver, reply cards from the Mac, picked by breath code or tap.
    let conversation = ConversationModel()

    @ObservationIgnored private let forwarder = Forwarder()
    @ObservationIgnored private var link: BridgeClient?
    @ObservationIgnored private var recording: Task<Void, Never>?
    @ObservationIgnored private var subscriptions = Set<AnyCancellable>()
    @ObservationIgnored private var wantsToken = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var lastCoherenceNote: (at: Date, stage: String, reason: String)?
    /// Stable, random and opaque, as the SDK asks: the first registration creates the account, later ones sign the
    /// same user back in.
    @ObservationIgnored private let userId: String

    init() {
        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: "sdkUserId") {
            userId = id
        } else {
            userId = "breathtalk-" + UUID().uuidString.lowercased()
            defaults.set(userId, forKey: "sdkUserId")
        }
        macAddress = defaults.string(forKey: "macAddress") ?? ""
        linkCode = defaults.string(forKey: "linkCode") ?? ""
        buzzIntensity = defaults.object(forKey: "buzzIntensity") as? Int ?? 50
        game.buzzBand = { [weak self] in self?.buzz() }
        game.cueBandStart = { [weak self] in self?.cueStart() }
        game.sendToMac = { [weak self] in self?.link?.send($0) }
        game.suggestedReplies = { [weak self] in self?.conversation.exchange?.cards?.map(\.text) ?? [] }
        conversation.sendToMac = { [weak self] in self?.link?.send($0) }
        conversation.isLinked = { [weak self] in self?.macConnected == true }
        conversation.minPeak = { [weak self] sigma in self?.game.minPeak(forSigma: sigma) ?? CrossOffOptions.defaultMinPeak }
    }

    /// The tab on screen changed (and once at launch). One band feeds every tab, and only the tab in front may act on
    /// it: the others keep their pipelines settling but read no beats, pick nothing and say nothing. The calibration run
    /// takes the band's samples from the game, so it ends when its tab is left (finished or not): the game gets its band
    /// pipeline back and restarts, instead of staying parked behind a run nobody is looking at.
    func tabChanged(_ tab: String) {
        if tab != "calibrate" { game.endCalibration() }
        game.setOnScreen(tab == "game")
        conversation.setOnScreen(tab == "conversation")
    }

    /// Every scene-phase change. Each is sent to the Mac as an event, so `breathtalk inspect` can line gaps up with it.
    func phaseChanged(_ phase: AppPhase) {
        event("app.\(phase.rawValue)")
        switch phase {
        case .active: becameActive()
        case .background: if streaming { backgroundedWhileStreaming = Date() }
        case .inactive: break
        }
    }

    /// Launch and every return to the foreground.
    func becameActive() {
        if !started {
            started = true
            #if DEBUG
            // The simulated band stands in for the SDK, whose published state would otherwise land a beat later
            // and report it disconnected.
            if FakeBand.Options.fromLaunch() == nil { subscribe() }
            #else
            subscribe()
            #endif
            connectToMac()
            #if DEBUG
            startFakeBandIfRequested()
            #endif
        }
        Task { await refreshSession() }
    }

    // MARK: The Mac

    func connectToMac() {
        link?.stop()
        link = nil
        forwarder.client = nil
        macConnected = false
        guard let target = Self.target(from: macAddress) else {
            macState = "That Mac address isn't valid. Use 192.168.1.20 or 192.168.1.20:7468."
            return
        }
        let client = BridgeClient(target: target)
        link = client
        forwarder.client = client
        client.start { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
    }

    /// "" finds the Mac over Bonjour; otherwise "host", "host:port", or "[IPv6]:port". Nil if the port is invalid.
    static func target(from text: String) -> BridgeClient.Target? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .discover }
        var host = trimmed
        var portText: Substring?
        if trimmed.hasPrefix("["), let close = trimmed.firstIndex(of: "]") {
            host = String(trimmed[trimmed.index(after: trimmed.startIndex)..<close])
            let rest = trimmed[trimmed.index(after: close)...]
            if !rest.isEmpty {
                guard rest.hasPrefix(":") else { return nil }
                portText = rest.dropFirst()
            }
        } else if trimmed.filter({ $0 == ":" }).count == 1, let colon = trimmed.firstIndex(of: ":") {
            host = String(trimmed[..<colon])
            portText = trimmed[trimmed.index(after: colon)...]
        }
        guard !host.isEmpty else { return nil }
        guard let portText else { return .host(host, port: BridgeServer.defaultPort) }
        guard let port = UInt16(portText), port > 0 else { return nil }
        return .host(host, port: port)
    }

    private func handle(_ event: BridgeClient.Event) {
        switch event {
        case .searching:
            macState = macAddress.isEmpty ? "Looking for the Mac…" : "Connecting to \(macAddress)…"
        case .connected(let endpoint):
            macConnected = true
            macState = "Connected to \(endpoint)"
            link?.send(.hello(device: Self.deviceDescription, sdk: SB_SDK.version, code: linkCode))
            sendStatus()
            if wantsToken { requestToken() }
        case .disconnected(let reason):
            macConnected = false
            macState = "Lost the Mac (\(reason)); retrying…"
            board = []
            emergency = ""
            screen = nil
            countdownFrom = nil
            // No relay, so no reply server: a reply round can't be confirmed.
            game.linkLost()
            conversation.linkLost()
            if signingIn {
                signingIn = false
                wantsToken = true
            }
        case .message(let message):
            switch message {
            case .token(let sdkToken, let organizationId):
                register(sdkToken: sdkToken, organizationId: organizationId)
            case .tokenFailed(let reason):
                signingIn = false
                note("The Mac couldn't get a sign-in token: \(reason)")
            case .buzz(let seconds):
                buzz(seconds: seconds)
            case .cueStart:
                cueStart()
            case .board(let phrases, let emergency):
                board = phrases
                self.emergency = emergency
            case .screen(let state):
                if state.phrase == nil {
                    countdownFrom = nil
                } else if state.phrase != screen?.phrase || countdownFrom == nil {
                    countdownFrom = state.speaksIn
                }
                screen = state
            case .reply(let state):
                if conversation.claims(state) { conversation.reply(state) } else { game.reply(state) }
            case .refused(let reason):
                // Stop retrying with the same code; editing it (or tapping Reconnect) starts again.
                link?.stop()
                link = nil
                forwarder.client = nil
                macConnected = false
                macState = "The Mac turned the phone away: \(reason)"
            default:
                break
            }
        }
    }

    private static var deviceDescription: String {
        #if canImport(UIKit)
        "\(UIDevice.current.model) (iOS \(UIDevice.current.systemVersion))"
        #else
        "iPhone"
        #endif
    }

    // MARK: Sign-in

    private func refreshSession() async {
        if case .needsRegistration = await sensorBio.hydrateSession() { requestToken() }
    }

    /// Asks the Mac for a single-use token; the SDK key never comes to the phone.
    func requestToken() {
        guard !signingIn else { return }
        guard macConnected else {
            wantsToken = true
            note("Sign-in waits for the Mac")
            return
        }
        wantsToken = false
        signingIn = true
        link?.send(.needToken)
    }

    private func register(sdkToken: String, organizationId: String) {
        Task {
            SB_SDK.sdkCredentials = SB_SDKCredentials(organizationId: organizationId, sdkToken: sdkToken)
            do {
                switch try await sensorBio.registerUser(userId: userId) {
                case .success: note("Signed in")
                case .failure(let errorCode): note("Sign-in failed: \(errorCode)")
                @unknown default: note("Sign-in finished with an outcome this build doesn't know")
                }
            } catch {
                note("Sign-in failed: \(error.localizedDescription)")
            }
            signingIn = false
            sendStatus()
        }
    }

    // MARK: Pairing

    func startPairing() { sensorBio.beginPairing() }
    func select(_ device: SB_DiscoveredDevice) { sensorBio.selectDevice(device.id) }
    func closePairing() { sensorBio.endPairing() }

    var bandDescription: String {
        switch pairing {
        case .scanning: "scanning"
        case .connecting(let device): "connecting to \(device.name)"
        case .awaitingConfirmation: "press the band's button"
        case .paired(let device): "paired \(device.name)"
        case .failed(let failure): "pairing failed: \(failure)"
        case nil: connected ? "connected" : haveDevice ? "paired, not connected" : "no band"
        @unknown default: "pairing"
        }
    }

    // MARK: Streaming

    func startStreaming() {
        #if DEBUG
        if let fakeBand {
            streaming = true
            fakeBand.start()
            return
        }
        #endif
        guard recording == nil else { return }
        streaming = true
        backgroundedWhileStreaming = nil
        forwarder.reset()
        setScreenAwake(true)
        sendStatus()
        let mode = self.mode
        event("recording.start", "mode=\(mode.rawValue)")
        recording = Task { [weak self] in
            do {
                // A recording outlives an app that ends mid-stream (killed, or reinstalled from Xcode): the SDK keeps it
                // and the band keeps streaming into it, so starting another fails with `alreadyRecording`. Drop it first.
                if sensorBio.activeRecording != nil {
                    self?.note("Ending the recording left from the last launch")
                    sensorBio.cancelCurrentRecording()
                    var waited = 0
                    while sensorBio.activeRecording != nil, waited < 30 {
                        try await Task.sleep(for: .milliseconds(100))
                        waited += 1
                    }
                }
                switch mode {
                case .activity:
                    try await sensorBio.recordActivity(activityName: "BreathTalk", minDuration: 0)
                case .meditation:
                    try await sensorBio.recordMeditation(duration: 3600, minDuration: 0, sessionName: "BreathTalk")
                case .coherence:
                    try await sensorBio.startCoherence(activityName: "BreathTalk", duration: 3600, minDuration: 0)
                case .detailed:
                    try await sensorBio.recordDetailedBiometrics(duration: 3600, minDuration: 0)
                }
            } catch is CancellationError {
            } catch {
                self?.note("Recording stopped: \(error.localizedDescription)")
            }
            self?.recordingEnded()
        }
    }

    /// Cancelling the recording task stops the band's stream without finishing (and uploading) a workout.
    func stopStreaming() {
        #if DEBUG
        if let fakeBand {
            fakeBand.stop()
            streaming = false
            return
        }
        #endif
        recording?.cancel()
    }

    #if DEBUG
    @ObservationIgnored private var fakeBand: FakeBand?

    /// Tests on the simulator (no Bluetooth): `-fakeBand YES` stands a simulated band and wearer in for the SDK. The
    /// band reads as signed in, paired, worn and streaming, and its streams feed the Game and Conversation tabs exactly
    /// where the SDK's do. See FakeBand.
    private func startFakeBandIfRequested() {
        guard fakeBand == nil, let options = FakeBand.Options.fromLaunch() else { return }
        let band = FakeBand(options: options, game: game, conversation: conversation)
        fakeBand = band
        signedIn = true
        haveDevice = true
        connected = true
        worn = true
        deviceName = "Simulated band"
        battery = 80
        note("Simulated band (seed \(options.seed), noise \(options.noise))")
        startStreaming()
    }
    #endif

    private func recordingEnded() {
        event("recording.end")
        recording = nil
        streaming = false
        setScreenAwake(false)
        sendStatus()
    }

    /// Keeps the screen on while streaming, so iOS doesn't suspend the Wi-Fi link to the Mac.
    private func setScreenAwake(_ awake: Bool) {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = awake
        #endif
    }

    func buzz(seconds: Int = 1) {
        let intensity = buzzIntensity
        Task {
            do {
                try await sensorBio.hapticMotor(pulse: false, intensity: intensity, for: max(1, seconds))
            } catch {
                note("Buzz failed: \(error.localizedDescription)")
            }
        }
    }

    /// Tells the wearer to start breathing: the band lights green and pulses, unlike the steady buzz that confirms a word.
    /// The two run side by side, so a light the band refuses doesn't hold up the pulse.
    func cueStart() {
        let intensity = buzzIntensity
        Task {
            do {
                try await sensorBio.userLED(green: true, for: 3)
            } catch {
                note("Start light failed: \(error.localizedDescription)")
            }
        }
        Task {
            do {
                try await sensorBio.hapticMotor(pulse: true, intensity: intensity, for: 2)
            } catch {
                note("Start buzz failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: SDK state

    private func subscribe() {
        // Live streams go straight to the Mac from whatever queue the SDK uses; only the counters touch the UI.
        let forwarder = forwarder
        sensorBio.bbi.sink { sample in forwarder.beat(t: sample.0, ms: sample.1) }.store(in: &subscriptions)
        sensorBio.ppg.sink { sample in forwarder.ppg(t: sample.0, value: sample.1) }.store(in: &subscriptions)
        sensorBio.snr.sink { sample in forwarder.snr(t: sample.0, db: sample.1) }.store(in: &subscriptions)
        sensorBio.hr.sink { sample in forwarder.hr(t: sample.0, bpm: sample.1) }.store(in: &subscriptions)
        sensorBio.rr.sink { sample in forwarder.rr(t: sample.0, perMinute: sample.1) }.store(in: &subscriptions)
        Timer.publish(every: 1, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.stats = forwarder.stats }
            .store(in: &subscriptions)

        let main = DispatchQueue.main
        // The phone's own wave game (Game tab) reads the same streams, on the main queue.
        let game = game
        sensorBio.bbi.receive(on: main).sink { game.band(.bbi(t: $0.0, ms: $0.1)) }.store(in: &subscriptions)
        sensorBio.ppg.receive(on: main).sink { game.band(.ppg(t: $0.0, value: Double($0.1))) }.store(in: &subscriptions)
        sensorBio.snr.receive(on: main).sink { game.band(.snr(t: Int64($0.0), db: Double($0.1))) }.store(in: &subscriptions)
        sensorBio.hr.receive(on: main).sink { game.band(.hr(t: Int64($0.0), bpm: $0.1)) }.store(in: &subscriptions)
        // And the Conversation tab's own breath reader, for picking reply cards by code.
        let conversation = conversation
        sensorBio.bbi.receive(on: main).sink { conversation.band(.bbi(t: $0.0, ms: $0.1)) }.store(in: &subscriptions)
        sensorBio.ppg.receive(on: main).sink { conversation.band(.ppg(t: $0.0, value: Double($0.1))) }.store(in: &subscriptions)
        sensorBio.snr.receive(on: main).sink { conversation.band(.snr(t: Int64($0.0), db: Double($0.1))) }.store(in: &subscriptions)
        sensorBio.hr.receive(on: main).sink { conversation.band(.hr(t: Int64($0.0), bpm: $0.1)) }.store(in: &subscriptions)

        sensorBio.$session.receive(on: main)
            .sink { [weak self] session in self?.signedIn = session != nil; self?.sendStatus() }
            .store(in: &subscriptions)
        sensorBio.reauthenticationRequired.receive(on: main)
            .sink { [weak self] in self?.note("The SDK session ended; signing in again"); self?.requestToken() }
            .store(in: &subscriptions)
        sensorBio.$pairingState.receive(on: main)
            .sink { [weak self] state in self?.pairing = state; self?.sendStatus() }
            .store(in: &subscriptions)
        sensorBio.$haveDevice.receive(on: main)
            .sink { [weak self] value in self?.haveDevice = value; self?.sendStatus() }
            .store(in: &subscriptions)
        sensorBio.$connected.receive(on: main)
            .sink { [weak self] value in self?.connected = value; self?.sendStatus() }
            .store(in: &subscriptions)
        sensorBio.$pairedDevice.receive(on: main)
            .sink { [weak self] device in self?.deviceName = device?.name }
            .store(in: &subscriptions)
        sensorBio.$batteryLevel.receive(on: main)
            .sink { [weak self] value in self?.battery = value; self?.sendStatus() }
            .store(in: &subscriptions)
        sensorBio.$worn.receive(on: main)
            .sink { [weak self] value in self?.worn = value; self?.sendStatus() }
            .store(in: &subscriptions)

        // Band connection events, for lining stream gaps up on the Mac.
        sensorBio.deviceConnected.receive(on: main)
            .sink { [weak self] in self?.event("band.connected") }
            .store(in: &subscriptions)
        sensorBio.deviceFullyConfigured.receive(on: main)
            .sink { [weak self] in self?.event("band.configured") }
            .store(in: &subscriptions)
        sensorBio.deviceDisconnected.receive(on: main)
            .sink { [weak self] _ in self?.event("band.disconnected") }
            .store(in: &subscriptions)

        sensorBio.$isCoherenceAvailable.receive(on: main)
            .sink { [weak self] available in
                guard let self else { return }
                coherenceAvailable = available
                if !available, mode == .coherence, !streaming { mode = .activity }
            }
            .store(in: &subscriptions)
        sensorBio.coherence.receive(on: main)
            .sink { [weak self] reading in self?.coherenceReading(reading) }
            .store(in: &subscriptions)
    }

    /// Coherence readings come with every beat and once a second; the Mac gets one every 10 s, or when the stage or
    /// reason changes. Its beat count and beat age are an independent check on how many beats the band delivers.
    private func coherenceReading(_ reading: SB_CoherenceReading) {
        let stage = String(describing: reading.stage)
        let reason = String(describing: reading.reason)
        let now = Date()
        if let last = lastCoherenceNote, last.stage == stage, last.reason == reason, now.timeIntervalSince(last.at) < 10 { return }
        lastCoherenceNote = (now, stage, reason)
        func value(_ x: Double?, _ format: String) -> String { x.map { String(format: format, $0) } ?? "-" }
        link?.send(.note("coherence stage=\(stage) reason=\(reason) alignment=\(value(reading.alignment, "%.2f"))"
                         + " bpm=\(value(reading.breathsPerMinute, "%.1f")) beats=\(reading.acceptedBeats)"
                         + " artifact=\(String(format: "%.2f", reading.artifactRatio))"
                         + " beatAgeMs=\(reading.lastBeatAgeMs.map(String.init) ?? "-")"))
    }

    private func sendStatus() {
        link?.send(.status(BandStatus(signedIn: signedIn, band: bandDescription, streaming: streaming,
                                      battery: battery, worn: worn)))
    }

    /// Tells the Mac something happened, with the phone's time (a note sent from the background arrives late), in the
    /// form `breathtalk inspect` reads: `event <name> t=<epoch ms>[ <detail>]`. Not added to the on-screen log.
    private func event(_ name: String, _ detail: String? = nil) {
        let ms = Int64((Date().timeIntervalSince1970 * 1000).rounded())
        link?.send(.note(EventNote(name: name, phoneMs: ms, detail: detail).text))
    }

    private func note(_ text: String) {
        log.append(text)
        if log.count > 20 { log.removeFirst(log.count - 20) }
        link?.send(.note(text))
    }
}

/// What the band has streamed since Start, for the screen.
struct StreamStats: Sendable, Equatable {
    var beats = 0
    var lastInterval: Int?
    var lastSNR: Float?
    var ppgSamples = 0
    var hrSamples = 0
    var lastHR: Int?
    var rrSamples = 0
}

/// Forwards the SDK's live streams to the Mac from any thread, and counts them.
final class Forwarder: @unchecked Sendable {
    private let lock = NSLock()
    private var _client: BridgeClient?
    private var _stats = StreamStats()

    var client: BridgeClient? {
        get { lock.withLock { _client } }
        set { lock.withLock { _client = newValue } }
    }

    var stats: StreamStats { lock.withLock { _stats } }

    func reset() { lock.withLock { _stats = StreamStats() } }

    func beat(t: Int64, ms: Int) {
        let client = lock.withLock {
            _stats.beats += 1
            _stats.lastInterval = ms
            return _client
        }
        client?.send(.bbi(t: t, ms: ms))
    }

    func ppg(t: Int64, value: Float) {
        let client = lock.withLock {
            _stats.ppgSamples += 1
            return _client
        }
        client?.send(.ppg(t: t, value: Double(value)))
    }

    func snr(t: Int, db: Float) {
        let client = lock.withLock {
            _stats.lastSNR = db
            return _client
        }
        client?.send(.snr(t: Int64(t), db: Double(db)))
    }

    func hr(t: Int, bpm: Int) {
        let client = lock.withLock {
            _stats.hrSamples += 1
            _stats.lastHR = bpm
            return _client
        }
        client?.send(.hr(t: Int64(t), bpm: bpm))
    }

    func rr(t: Int, perMinute: Int) {
        let client = lock.withLock {
            _stats.rrSamples += 1
            return _client
        }
        client?.send(.rr(t: Int64(t), perMinute: perMinute))
    }
}
