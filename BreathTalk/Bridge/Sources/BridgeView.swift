import SwiftUI
import SensorBioSDK

/// One screen, top to bottom in the order you use it (01 Bridge): the wordmark and Setup, the hero, the band card with
/// its checklist, one next-step button; then what's being said and the phrase board once the Mac sends them. Everything
/// a caregiver or developer sets up (Mac, sign-in, pairing, streaming, buzz, reply helper, advanced) lives in
/// `SetupSheet`.
struct BridgeView: View {
    @Bindable var model: BridgeModel
    /// Switches the app's tab (the next step's "Start calibration" / "Start talking").
    var openTab: (String) -> Void = { _ in }
    @State private var setup: SetupSheet.Focus?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                hero
                bandCard
                    .padding(.top, Theme.Space.s5)
                stillnessTip
                    .padding(.top, Theme.Space.s4)
                nextStepButton
                    .padding(.top, Theme.Space.s6)
                Text("Assistive communication aid. Not a medical device.")
                    .themeType(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, Theme.Space.s3)
                if !model.board.isEmpty {
                    SayingCard(screen: model.screen, onBoard: model.board.contains { $0.shortcut == model.screen?.phrase })
                        .padding(.top, Theme.Space.s6)
                    PhraseBoard(board: model.board, emergency: model.emergency, screen: model.screen)
                        .padding(.top, Theme.Space.s5)
                }
            }
            .padding(.horizontal, Theme.Space.screenH)
            .padding(.top, Theme.Space.s3)
            .padding(.bottom, Theme.Space.s6)
        }
        .themeScreen()
        .tint(Theme.dot)
        .sheet(item: $setup) { focus in
            SetupSheet(model: model, focus: focus)
        }
    }

    // MARK: Hero

    private var header: some View {
        HStack {
            Text("BreathTalk")
                .themeType(.headline)
                .foregroundStyle(Theme.wordmark)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Theme.Space.s3)
            Button("Setup") { setup = .top }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("bridge.setupButton")
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s3) {
            Text("Speak with your breath.")
                .themeType(.voiceLarge)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Wear the band, breathe on purpose, and BreathTalk says your words out loud.")
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, Theme.Space.s5)
    }

    private var bandState: StatusLine.Band {
        StatusLine.band(connected: model.connected, streaming: model.streaming, settling: model.game.settling,
                        warning: model.game.signalWarning, confidence: model.game.lastConfidence, worn: model.worn)
    }

    private var bandCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s4) {
            HStack(spacing: Theme.Space.s3) {
                Text(model.deviceName ?? "Sensor Bio band")
                    .themeType(.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Theme.Space.s2)
                SignalBadge(text: bandState.badgeText, level: bandState.level)
            }

            Rectangle().fill(Theme.strokeSubtle).frame(height: Theme.Stroke.hairline)

            VStack(alignment: .leading, spacing: Theme.Space.s4) {
                CheckRow(title: "Mac linked",
                         subtitle: model.macConnected ? "Linked to the Mac" : "Open BreathTalk on a Mac on the same Wi-Fi",
                         state: model.macConnected ? .done : .pending)
                    .accessibilityIdentifier("bridge.check.mac")
                CheckRow(title: "Band paired",
                         subtitle: model.connected ? "Connected through this iPhone"
                            : !model.signedIn ? "Sign in through the Mac first" : "Hold the band near this phone",
                         state: model.connected ? .done : .pending)
                    .accessibilityIdentifier("bridge.check.paired")
                CheckRow(title: "Snug on the wrist",
                         subtitle: model.worn == false ? "Not on the wrist. Slide it on snugly." : "Sensor flat against the skin",
                         state: model.worn == true ? .done : model.worn == false ? .problem : .pending)
                    .accessibilityIdentifier("bridge.check.worn")
                CheckRow(title: "Reading breaths",
                         subtitle: model.streaming ? (model.game.settling ? StatusLine.Band.settling : .reading).text
                            : "Starts once the band is on",
                         state: model.streaming && !model.game.settling ? .done : .pending)
                    .accessibilityIdentifier("bridge.check.streaming")
            }
        }
        .themeCard()
    }

    private var stillnessTip: some View {
        Label {
            Text("Rest your arm and stay still while you talk. Movement blurs the signal.")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "hand.raised")
                .accessibilityHidden(true)
        }
        .themeType(.footnote)
        .foregroundStyle(Theme.textSecondary)
    }

    // MARK: Next step

    enum NextStep: Equatable {
        case linkMac, signIn, pair, stream, calibrate, talk

        var title: String {
            switch self {
            case .linkMac: "Link the Mac"
            case .signIn: "Sign in"
            case .pair: "Pair the band"
            case .stream: "Start reading breaths"
            case .calibrate: "Start calibration"
            case .talk: "Start talking"
            }
        }
    }

    /// Pure: the one thing to do next, in the order setup needs it.
    static func nextStep(macConnected: Bool, signedIn: Bool, connected: Bool, streaming: Bool,
                         calibrated: Bool = false) -> NextStep {
        if !connected {
            if signedIn { return .pair }
            return macConnected ? .signIn : .linkMac
        }
        guard streaming else { return .stream }
        return calibrated ? .talk : .calibrate
    }

    private var nextStepButton: some View {
        let step = Self.nextStep(macConnected: model.macConnected, signedIn: model.signedIn,
                                 connected: model.connected, streaming: model.streaming,
                                 calibrated: model.game.calibratedMinPeak != nil)
        return Button {
            switch step {
            case .linkMac:
                setup = .top
            case .signIn:
                model.requestToken()
            case .pair:
                // Pairing already under way: reopen the sheet to see it rather than start over.
                if model.pairing == nil { model.startPairing() }
                setup = .band
            case .stream:
                model.startStreaming()
            case .calibrate:
                model.game.beginCalibration()
                openTab("calibrate")
            case .talk:
                openTab("game")
            }
        } label: {
            Text(step == .signIn && model.signingIn ? "Signing in through the Mac…" : step.title)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(step == .signIn && model.signingIn)
        .accessibilityIdentifier("bridge.nextStep")
    }
}

/// A blocking band or stream problem: the warning color, always with the triangle glyph so it never relies on color.
struct WarningLabel: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
                .themeType(.footnote)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
        }
    }
}
