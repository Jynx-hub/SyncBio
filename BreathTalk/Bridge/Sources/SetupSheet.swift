import SwiftUI
import SensorBioSDK

/// Everything a caregiver (or developer) sets up, off the patient's screen: the Mac link, the Sensor Bio account, the
/// band (pairing, reading breaths, buzz), the reply helper's server, and Advanced (breath sensitivity, diagnostics, log).
struct SetupSheet: View {
    /// Where the sheet opens: the top, or scrolled to the band while pairing.
    enum Focus: String, Identifiable {
        case top, band
        var id: String { rawValue }
    }

    @Bindable var model: BridgeModel
    var focus: Focus = .top
    @Environment(\.dismiss) private var dismiss
    @State private var showDiagnostics = false
    @State private var showLog = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.s3) {
                    header
                    macSection
                    accountSection
                    bandSection
                        .id(Focus.band)
                    replySection
                    advancedSection
                }
                .padding(.horizontal, Theme.Space.screenH)
                .padding(.top, Theme.Space.s5)
                .padding(.bottom, Theme.Space.s6)
            }
            .onAppear {
                if focus == .band { proxy.scrollTo(Focus.band, anchor: .top) }
            }
        }
        .themeScreen()
        .tint(Theme.breath)
    }

    private var header: some View {
        HStack {
            Text("Setup")
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Theme.Space.s3)
            Button("Done") { dismiss() }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("setup.done")
        }
    }

    // MARK: Mac

    private var macSection: some View {
        section("Mac", note: "Open BreathTalk on a Mac on the same Wi-Fi. It shows the link code, and its address in case the phone can't find it.") {
            Label {
                Text(model.macState)
                    .themeType(.callout)
                    .foregroundStyle(model.macConnected ? Theme.textPrimary : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: model.macConnected ? "checkmark.circle.fill" : "wifi.exclamationmark")
                    .foregroundStyle(model.macConnected ? Theme.good : Theme.textSecondary)
            }
            divider
            field("Link code", text: $model.linkCode, mono: true)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .onSubmit { model.connectToMac() }
            field("Mac address (only if it isn't found)", text: $model.macAddress, mono: true)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.numbersAndPunctuation)
                #endif
                .onSubmit { model.connectToMac() }
                .accessibilityIdentifier("setup.macAddress")
            Button("Connect") { model.connectToMac() }
                .buttonStyle(OutlineButtonStyle())
                .accessibilityIdentifier("setup.connectMac")
        }
    }

    // MARK: Account

    private var accountSection: some View {
        section("Sensor Bio account") {
            if model.signedIn {
                statusLabel("Signed in", glyph: "checkmark.circle.fill", tint: Theme.good)
            } else if model.signingIn {
                statusLabel("Signing in through the Mac…", glyph: "hourglass")
            } else {
                Text("The Mac provides the sign-in, so link it first.")
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                Button("Sign in") { model.requestToken() }
                    .buttonStyle(OutlineButtonStyle())
                    .disabled(!model.macConnected)
                    .accessibilityIdentifier("setup.signIn")
            }
        }
    }

    // MARK: Band

    private var bandSection: some View {
        section("Band", note: "Keep the app in front and the phone near the band while it reads breaths.") {
            pairing
            divider
            if let when = model.backgroundedWhileStreaming {
                WarningLabel(text: "The app went to the background at \(when.formatted(date: .omitted, time: .standard)) while reading, so it paused. Keep the app in front.")
            }
            HStack(spacing: Theme.Space.s3) {
                Button("Buzz band") { model.buzz() }
                    .buttonStyle(OutlineButtonStyle())
                    .disabled(!model.connected)
                    .accessibilityIdentifier("setup.buzz")
                if model.streaming {
                    Button("Stop reading") { model.stopStreaming() }
                        .buttonStyle(OutlineButtonStyle())
                        .accessibilityIdentifier("setup.stopStreaming")
                } else {
                    Button("Start reading") { model.startStreaming() }
                        .buttonStyle(OutlineButtonStyle())
                        .disabled(!model.connected)
                        .accessibilityIdentifier("setup.startStreaming")
                }
            }
            Stepper(value: $model.buzzIntensity, in: 0...100, step: 10) {
                Text("Letter buzz strength \(model.buzzIntensity)")
                    .themeType(.callout)
                    .foregroundStyle(Theme.textPrimary)
            }
            divider
            Menu {
                Picker("Recording", selection: $model.mode) {
                    Text("Activity").tag(BridgeModel.Mode.activity)
                    Text("Meditation").tag(BridgeModel.Mode.meditation)
                    if model.coherenceAvailable {
                        Text("Coherence").tag(BridgeModel.Mode.coherence)
                    }
                    Text("Detailed biometrics").tag(BridgeModel.Mode.detailed)
                }
            } label: {
                menuRow("Recording", value: Self.name(of: model.mode))
            }
            .disabled(model.streaming)
        }
    }

    @ViewBuilder
    private var pairing: some View {
        switch model.pairing {
        case .scanning(let devices):
            if devices.isEmpty {
                statusLabel("Looking for bands nearby…", glyph: "dot.radiowaves.left.and.right")
            }
            ForEach(devices, id: \.id) { device in
                Button(device.name) { model.select(device) }
                    .buttonStyle(OutlineButtonStyle())
            }
            Button("Cancel") { model.closePairing() }
                .buttonStyle(QuietButtonStyle())
        case .connecting(let device):
            statusLabel("Connecting to \(device.name)…", glyph: "hourglass")
        case .awaitingConfirmation(let device):
            statusLabel("Press the button on \(device.name) (it's blinking)", glyph: "hand.tap")
        case .paired(let device):
            statusLabel("Paired \(device.name)", glyph: "checkmark.circle.fill", tint: Theme.good)
            Button("Done") { model.closePairing() }
                .buttonStyle(OutlineButtonStyle())
        case .failed(let failure):
            WarningLabel(text: Self.message(for: failure))
            HStack(spacing: Theme.Space.s3) {
                Button("Retry") { model.startPairing() }
                    .buttonStyle(OutlineButtonStyle())
                Button("Close") { model.closePairing() }
                    .buttonStyle(OutlineButtonStyle())
            }
        case nil:
            row(model.deviceName ?? "No band yet", value: model.battery.map { "\($0)% battery" } ?? model.bandDescription)
            if model.worn == false { WarningLabel(text: "Not on the wrist") }
            Button(model.haveDevice ? "Pair a different band" : "Pair a band") { model.startPairing() }
                .buttonStyle(OutlineButtonStyle())
                .disabled(!model.signedIn)
        @unknown default:
            row("Status", value: model.bandDescription)
            Button("Close") { model.closePairing() }
                .buttonStyle(OutlineButtonStyle())
        }
    }

    // MARK: Reply helper

    private var replySection: some View {
        section("Reply helper", note: "The address of the Mac that suggests replies on the Conversation tab.") {
            HStack(spacing: Theme.Space.s3) {
                Text("Server")
                    .themeType(.callout)
                    .foregroundStyle(Theme.textPrimary)
                field("Reply server", text: Bindable(model.conversation).serverAddress, mono: true)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.numbersAndPunctuation)
                    #endif
                    .accessibilityIdentifier("setup.replyServer")
            }
        }
    }

    // MARK: Advanced

    private var advancedSection: some View {
        let game = Bindable(model.game)
        return section("Advanced") {
            Menu {
                Picker("Breath sensitivity", selection: game.minPeakChoice) {
                    if model.game.calibratedMinPeak != nil {
                        Text("Calibrated").tag(GameModel.MinPeakChoice.calibrated)
                    }
                    Text("More sensitive").tag(GameModel.MinPeakChoice.manual(5))
                    Text("Normal").tag(GameModel.MinPeakChoice.manual(6))
                    Text("Less sensitive").tag(GameModel.MinPeakChoice.manual(7))
                }
            } label: {
                menuRow("Breath sensitivity", value: Self.name(of: model.game.minPeakChoice))
            }
            .accessibilityIdentifier("setup.sensitivity")
            divider
            toggle("Inhale / exhale (experimental)", isOn: game.inhaleExhale)
            toggle("Band starts from last time", isOn: game.useProfile)
            if model.game.calibratedMinPeak != nil || model.game.useProfile {
                divider
            }
            if model.game.calibratedMinPeak != nil {
                Button("Forget calibration") { model.game.forgetCalibration() }
                    .buttonStyle(InkTextButtonStyle())
                    .accessibilityIdentifier("setup.forgetCalibration")
            }
            if model.game.useProfile {
                Button("Forget last time") { model.game.forgetProfile() }
                    .buttonStyle(InkTextButtonStyle())
            }
            divider
            disclosure("Diagnostics", isExpanded: $showDiagnostics) {
                row("Beats", value: "\(model.stats.beats)")
                if let interval = model.stats.lastInterval {
                    row("Last beat", value: "\(interval) ms (\(60_000 / max(interval, 1)) bpm)")
                }
                if let snr = model.stats.lastSNR {
                    row("Signal", value: String(format: "%.1f dB", snr))
                }
                row("Heart rate", value: model.stats.lastHR.map { "\($0) bpm (\(model.stats.hrSamples))" } ?? "\(model.stats.hrSamples)")
                row("PPG samples", value: "\(model.stats.ppgSamples)")
                Text("Beats should climb about once a second. If they stay at 0, stop and try another recording; the Mac falls back to heart rate, then PPG.")
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            if !model.log.isEmpty {
                divider
                disclosure("Log", isExpanded: $showLog) {
                    ForEach(Array(model.log.enumerated().reversed()), id: \.offset) { _, line in
                        Text(line)
                            .themeType(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    // MARK: Pieces

    /// A t-label header over a DS card, with an optional note under the card.
    private func section<Content: View>(_ title: String, note: String? = nil,
                                        @ViewBuilder content: @escaping () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            SectionLabel(title)
                .padding(.top, Theme.Space.s3)
            VStack(alignment: .leading, spacing: Theme.Space.s3) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .themeCard()
            if let note {
                Text(note)
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.strokeSubtle).frame(height: Theme.Stroke.hairline)
    }

    private func row(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s3) {
            Text(title)
                .themeType(.callout)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: Theme.Space.s2)
            Text(value)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func menuRow(_ title: String, value: String) -> some View {
        HStack(spacing: Theme.Space.s2) {
            Text(title)
                .themeType(.callout)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: Theme.Space.s2)
            Text(value)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
            Image(systemName: "chevron.up.chevron.down")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: Theme.Size.hitTarget)
        .contentShape(Rectangle())
    }

    private func field(_ prompt: String, text: Binding<String>, mono: Bool = false) -> some View {
        TextField(prompt, text: text)
            .font(mono ? Theme.Font.code : Theme.Font.body)
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, Theme.Space.s3)
            .frame(minHeight: Theme.Size.hitTarget)
            .background(Theme.surfaceSunken, in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous))
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .themeType(.callout)
                .foregroundStyle(Theme.textPrimary)
        }
        .tint(Theme.breath)
        .frame(minHeight: Theme.Size.hitTarget)
    }

    private func statusLabel(_ text: String, glyph: String, tint: Color = Theme.textSecondary) -> some View {
        Label {
            Text(text)
                .themeType(.callout)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: glyph).foregroundStyle(tint)
        }
    }

    private func disclosure<Content: View>(_ title: String, isExpanded: Binding<Bool>,
                                           @ViewBuilder content: @escaping () -> Content) -> some View {
        DisclosureGroup(isExpanded: isExpanded) {
            VStack(alignment: .leading, spacing: Theme.Space.s2) {
                content()
            }
            .padding(.top, Theme.Space.s2)
        } label: {
            Text(title)
                .themeType(.callout)
                .foregroundStyle(Theme.textPrimary)
                .frame(minHeight: Theme.Size.hitTarget)
        }
    }

    private static func name(of mode: BridgeModel.Mode) -> String {
        switch mode {
        case .activity: "Activity"
        case .meditation: "Meditation"
        case .coherence: "Coherence"
        case .detailed: "Detailed biometrics"
        }
    }

    private static func name(of choice: GameModel.MinPeakChoice) -> String {
        switch choice {
        case .calibrated: "Calibrated"
        case .manual(let value) where value < 6: "More sensitive"
        case .manual(let value) where value > 6: "Less sensitive"
        case .manual: "Normal"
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

/// A rare, non-emergency action such as "Forget calibration": plain ink text, never red (danger is for emergencies).
private struct InkTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .themeType(.callout)
            .foregroundStyle(Theme.textPrimary)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
    }
}
