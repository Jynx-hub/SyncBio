import SwiftUI
import SensorBioSDK

/// One screen, top to bottom in the order you use it (01 Connect): the hero with the band card, its checklist and one
/// next-step button; then what's being said and the phrase board once the Mac sends them; then the setup sections
/// (Mac, sign-in, band, stream, buzz), shown until the band is paired and behind a "Bridge setup" row after that.
struct BridgeView: View {
    @Bindable var model: BridgeModel
    @AppStorage("tab") private var tab = "bridge"
    @State private var showSetup = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    heroSection(proxy)
                    if !model.board.isEmpty {
                        TalkSection(screen: model.screen, onBoard: model.board.contains { $0.shortcut == model.screen?.phrase })
                        PhraseBoardSection(board: model.board, emergency: model.emergency, screen: model.screen,
                                           countdownFrom: model.countdownFrom)
                    }
                    setupToggle
                    if setupVisible {
                        Group {
                            macSection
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
                        .listRowBackground(Theme.card)
                    }
                }
                .scrollContentBackground(.hidden)
                .themeScreen()
            }
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        .tint(Theme.dot)
    }

    // MARK: Hero

    private func heroSection(_ proxy: ScrollViewProxy) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "waveform.path")
                        .font(.system(size: 20, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("BreathTalk").themeType(.headline)
                }
                .foregroundStyle(Theme.wordmark)
                .accessibilityElement(children: .combine)

                Text("Speak with\nyour breath.")
                    .themeType(.displayLarge)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 28)
                    .accessibilityAddTraits(.isHeader)

                Text("BreathTalk turns deliberate breaths, read from your Sensor Bio band, into words and says them out loud. No tube in your mouth, no camera.")
                    .themeType(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)

                bandCard
                    .padding(.top, 24)

                Label {
                    Text("Rest your arm and stay still while you talk. Movement blurs the signal.")
                } icon: {
                    Image(systemName: "hand.raised")
                }
                .themeType(.footnote)
                .foregroundStyle(Theme.textTertiary)
                .padding(.top, 16)

                nextStepButton(proxy)
                    .padding(.top, 28)

                Text("Assistive communication aid. Not a medical device.")
                    .themeType(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
            }
            .padding(.top, 8)
            .padding(.bottom, 4)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private var bandCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "applewatch")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Theme.dot)
                    .frame(width: Theme.Size.iconCircle, height: Theme.Size.iconCircle)
                    .background(Theme.dotSoft, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.deviceName ?? "Sensor Bio band")
                        .themeType(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.bandDescription)
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(model.connected ? "Connected" : "Not connected")
                    .themeType(.subheadStrong)
                    .foregroundStyle(model.connected ? Theme.good : Theme.textTertiary)
            }
            .accessibilityElement(children: .combine)

            Rectangle().fill(Theme.strokeSubtle).frame(height: Theme.Stroke.hairline)

            VStack(alignment: .leading, spacing: 12) {
                CheckRow(title: "Mac linked", subtitle: model.macState,
                         state: model.macConnected ? .done : .pending)
                CheckRow(title: "Band paired",
                         subtitle: model.connected ? "Bluetooth, through this iPhone"
                            : !model.signedIn ? "Sign in through the Mac first" : nil,
                         state: model.connected ? .done : .pending)
                CheckRow(title: "Snug on your wrist",
                         subtitle: model.worn == true ? "Sensor flat against the skin"
                            : model.worn == false ? "Not on the wrist" : nil,
                         state: model.worn == true ? .done : model.worn == false ? .problem : .pending)
                CheckRow(title: "Streaming",
                         subtitle: model.streaming ? (model.game.settling ? StatusLine.Band.settling : .reading).text : nil,
                         state: model.streaming && !model.game.settling ? .done : .pending)
            }
        }
        .themeCard()
    }

    // MARK: Next step

    enum NextStep: Equatable {
        case linkMac, signIn, pair, stream, calibrate

        var title: String {
            switch self {
            case .linkMac: "Link the Mac"
            case .signIn: "Sign in"
            case .pair: "Pair a band"
            case .stream: "Start streaming"
            case .calibrate: "Start calibration"
            }
        }
    }

    /// Pure: the one thing to do next, in the order setup needs it.
    static func nextStep(macConnected: Bool, signedIn: Bool, connected: Bool, streaming: Bool) -> NextStep {
        if !connected {
            if signedIn { return .pair }
            return macConnected ? .signIn : .linkMac
        }
        return streaming ? .calibrate : .stream
    }

    private func nextStepButton(_ proxy: ScrollViewProxy) -> some View {
        let step = Self.nextStep(macConnected: model.macConnected, signedIn: model.signedIn,
                                 connected: model.connected, streaming: model.streaming)
        return Button {
            switch step {
            case .linkMac:
                showSetup = true
                withAnimation { proxy.scrollTo("mac", anchor: .top) }
            case .signIn:
                model.requestToken()
            case .pair:
                showSetup = true
                model.startPairing()
                withAnimation { proxy.scrollTo("band", anchor: .top) }
            case .stream:
                model.startStreaming()
            case .calibrate:
                model.game.beginCalibration()
                tab = "calibrate"
            }
        } label: {
            Text(step == .signIn && model.signingIn ? "Signing in through the Mac…" : step.title)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled((step == .signIn && model.signingIn) || (step == .pair && model.pairing != nil))
    }

    // MARK: Setup

    /// The setup sections stay open until the band is paired and signed in; after that they sit behind a row.
    private var setupForced: Bool { !model.signedIn || !model.connected }
    private var setupVisible: Bool { showSetup || setupForced }

    private var setupToggle: some View {
        Section {
            Button {
                withAnimation { showSetup.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "gearshape")
                        .foregroundStyle(Theme.dot)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bridge setup")
                            .themeType(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text(setupForced ? "Shown until the band is paired" : "Mac, account, band, stream and buzz")
                            .themeType(.footnote)
                            .foregroundStyle(Theme.textTertiary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .rotationEffect(.degrees(setupVisible ? 0 : -90))
                        .accessibilityHidden(true)
                }
            }
            .disabled(setupForced)
            .accessibilityValue(setupVisible ? "Expanded" : "Collapsed")
        }
        .listRowBackground(Theme.card)
    }

    private var macSection: some View {
        Section {
            Label(model.macState, systemImage: model.macConnected ? "desktopcomputer" : "wifi.exclamationmark")
                .foregroundStyle(model.macConnected ? .primary : .secondary)
                .id("mac")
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
        Section {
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
        } header: {
            Text("Band").id("band")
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
