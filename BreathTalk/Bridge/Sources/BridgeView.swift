import SwiftUI
import SensorBioSDK

/// One screen, top to bottom in the order you use it: Mac, then what's being said and the phrase board once the Mac
/// sends them, sign-in, band, stream, buzz.
struct BridgeView: View {
    @Bindable var model: BridgeModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    StatusLine(StatusLine.band(connected: model.connected, streaming: model.streaming,
                                               settling: model.game.settling, warning: nil, confidence: nil, worn: model.worn))
                }
                macSection
                if !model.board.isEmpty {
                    TalkSection(screen: model.screen, onBoard: model.board.contains { $0.shortcut == model.screen?.phrase })
                    PhraseBoardSection(board: model.board, emergency: model.emergency, screen: model.screen,
                                       countdownFrom: model.countdownFrom)
                }
                signInSection
                bandSection
                streamSection
                buzzSection
                if !model.log.isEmpty {
                    Section("Log") {
                        ForEach(Array(model.log.enumerated().reversed()), id: \.offset) { _, line in
                            Text(line).font(.footnote)
                        }
                    }
                }
            }
            .navigationTitle("BreathTalk Bridge")
        }
        .tint(Theme.ink)
    }

    private var macSection: some View {
        Section {
            Label(model.macState, systemImage: model.macConnected ? "desktopcomputer" : "wifi.exclamationmark")
                .foregroundStyle(model.macConnected ? .primary : .secondary)
            TextField("Link code (shown by breathtalk live)", text: $model.linkCode)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .onSubmit { model.connectToMac() }
            TextField("Mac address (only if it isn't found)", text: $model.macAddress)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.numbersAndPunctuation)
                #endif
                .onSubmit { model.connectToMac() }
            Button("Reconnect") { model.connectToMac() }
        } header: {
            Text("Mac")
        } footer: {
            Text("Run `breathtalk live` on a Mac on the same Wi-Fi. Its panel shows the link code, and its address in case Bonjour is blocked.")
        }
    }

    private var signInSection: some View {
        Section("Sensor Bio account") {
            if model.signedIn {
                Label("Signed in", systemImage: "checkmark.circle")
            } else if model.signingIn {
                Label("Signing in through the Mac…", systemImage: "hourglass")
            } else {
                Button("Sign in (the Mac provides the token)") { model.requestToken() }
                    .disabled(!model.macConnected)
            }
        }
    }

    @ViewBuilder
    private var bandSection: some View {
        Section("Band") {
            switch model.pairing {
            case .scanning(let devices):
                if devices.isEmpty {
                    Label("Looking for bands nearby…", systemImage: "dot.radiowaves.left.and.right")
                }
                ForEach(devices, id: \.id) { device in
                    Button(device.name) { model.select(device) }
                }
                Button("Cancel", role: .cancel) { model.closePairing() }
            case .connecting(let device):
                Label("Connecting to \(device.name)…", systemImage: "hourglass")
            case .awaitingConfirmation(let device):
                Label("Press the button on \(device.name) (it's blinking)", systemImage: "hand.tap")
            case .paired(let device):
                Label("Paired \(device.name)", systemImage: "checkmark.circle")
                Button("Done") { model.closePairing() }
            case .failed(let failure):
                WarningLabel(text: Self.message(for: failure))
                Button("Retry") { model.startPairing() }
                Button("Close") { model.closePairing() }
            case nil:
                LabeledContent("Status", value: model.bandDescription)
                if let name = model.deviceName { LabeledContent("Band", value: name) }
                if let battery = model.battery { LabeledContent("Battery", value: "\(battery)%") }
                if model.worn == false { WarningLabel(text: "Not on the wrist") }
                Button(model.haveDevice ? "Pair a different band" : "Pair a band") { model.startPairing() }
                    .disabled(!model.signedIn)
            @unknown default:
                LabeledContent("Status", value: model.bandDescription)
                Button("Close") { model.closePairing() }
            }
        }
    }

    private var streamSection: some View {
        Section {
            Picker("Recording", selection: $model.mode) {
                Text("Activity").tag(BridgeModel.Mode.activity)
                Text("Meditation").tag(BridgeModel.Mode.meditation)
                if model.coherenceAvailable {
                    Text("Coherence").tag(BridgeModel.Mode.coherence)
                }
                Text("Detailed biometrics").tag(BridgeModel.Mode.detailed)
            }
            .disabled(model.streaming)
            if let when = model.backgroundedWhileStreaming {
                WarningLabel(text: "The app went to the background at \(when.formatted(date: .omitted, time: .standard)) while streaming, so the stream paused. Keep the app in front.")
            }
            if model.streaming {
                Button("Stop streaming", role: .destructive) { model.stopStreaming() }
            } else {
                Button("Start streaming") { model.startStreaming() }
                    .disabled(!model.connected)
            }
            // Raw readings for engineers, collapsed so they stay off demo screens.
            DisclosureGroup("Diagnostics") {
                LabeledContent("Beats", value: "\(model.stats.beats)")
                if let interval = model.stats.lastInterval {
                    LabeledContent("Last beat", value: "\(interval) ms (\(60_000 / max(interval, 1)) bpm)")
                }
                if let snr = model.stats.lastSNR {
                    LabeledContent("Signal", value: String(format: "%.1f dB", snr))
                }
                LabeledContent("Heart rate", value: model.stats.lastHR.map { "\($0) bpm (\(model.stats.hrSamples))" } ?? "\(model.stats.hrSamples)")
                LabeledContent("PPG samples", value: "\(model.stats.ppgSamples)")
            }
        } header: {
            Text("Stream")
        } footer: {
            Text("Beats and heart rate should climb about once a second. If beats stay at 0, stop and try another recording; the Mac falls back to heart rate, then PPG. Keep the app in front and the phone near the band.")
        }
    }

    private var buzzSection: some View {
        Section("Letter buzz") {
            Stepper("Strength \(model.buzzIntensity)", value: $model.buzzIntensity, in: 0...100, step: 10)
            Button("Test buzz") { model.buzz() }
                .disabled(!model.connected)
        }
    }

    private static func message(for failure: SB_PairingFailure) -> String {
        switch failure {
        case .bluetoothOff: "Bluetooth is off. Turn it on in Control Center, then retry."
        case .scanTimeout: "No band found. Wake it and retry."
        case .connectTimeout: "Couldn't connect. Move closer and retry."
        case .connectionLost: "The band disconnected before pairing finished."
        case .notConfirmed: "The band's button wasn't pressed in time."
        case .deviceUnavailable: "That band is gone. Retry to scan again."
        @unknown default: "Pairing failed (\(failure))."
        }
    }
}

/// A blocking band or stream problem: the warning color, always with the triangle glyph so it never relies on color.
struct WarningLabel: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
        }
    }
}
