import BreathCore
import SwiftUI

/// The Calibrate tab: the current big-breath level in plain words, and the same calibration run the Game tab's sheet
/// uses (`CalibrationView` and `GameModel`'s session). `@Bindable` on the shared `BridgeModel` is required so a pair or
/// stream started on the Bridge tab updates this screen live.
struct CalibrationTabView: View {
    @Bindable var game: GameModel
    @Bindable var bridge: BridgeModel

    var body: some View {
        if let calibration = game.calibration {
            CalibrationView(model: calibration, streaming: bridge.streaming, band: band,
                            canStartStreaming: canStartStreaming, startStreaming: bridge.startStreaming,
                            close: game.endCalibration)
        } else {
            idle
        }
    }

    private var band: StatusLine.Band {
        StatusLine.band(connected: bridge.connected, streaming: bridge.streaming, settling: game.settling,
                        warning: game.signalWarning, confidence: game.lastConfidence, worn: bridge.worn)
    }

    private var canStartStreaming: Bool {
        BandStreamStatus.canStart(connected: bridge.connected, streaming: bridge.streaming)
    }

    private var idle: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.s4) {
                StatusRow(band: band)
                VStack(alignment: .leading, spacing: Theme.Space.s2) {
                    Text("Calibrate")
                        .themeType(.title)
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("A few big breaths teach BreathTalk what a deliberate breath looks like for you.")
                        .themeType(.body)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                levelCard
                Banner(kind: .caution, title: "Sit still, arm resting",
                       message: "Movement looks like breathing to the band.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.screenH)
            .padding(.top, Theme.Space.s2)
            .padding(.bottom, Theme.Space.s5)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Theme.Space.s2) {
                primary
                if !bridge.streaming,
                   BandStreamStatus.showsPairPrompt(connected: bridge.connected, streaming: bridge.streaming) {
                    Text("Pair and connect the band on the Bridge tab first.")
                        .themeType(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                if game.calibratedMinPeak != nil {
                    Button("Use the default level", action: game.forgetCalibration)
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("cal.useDefault")
                }
            }
            .padding(.horizontal, Theme.Space.screenH)
            .padding(.vertical, Theme.Space.s3)
            .background(Theme.bg)
        }
        .themeScreen()
    }

    /// One Bedside button: calibrate when the band is reading breaths, otherwise start it reading.
    @ViewBuilder
    private var primary: some View {
        if bridge.streaming {
            Button(action: game.beginCalibration) {
                Text(game.calibratedMinPeak == nil ? "Calibrate" : "Recalibrate")
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("cal.start")
        } else {
            Button("Start reading breaths") { bridge.startStreaming() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canStartStreaming)
                .accessibilityIdentifier("cal.start")
        }
    }

    private var levelCard: some View {
        let calibrated = game.calibratedMinPeak != nil
        return VStack(alignment: .leading, spacing: Theme.Space.s2) {
            Text("Big-breath level")
                .themeType(.overline)
                .foregroundStyle(Theme.textSecondary)
            Text(calibrated ? "Set for you · saved" : "Default")
                .themeType(.voiceMedium)
                .foregroundStyle(Theme.textPrimary)
            Text(calibrated
                 ? "Learned from your big breaths. It’s remembered across launches."
                 : "A standard level. Calibrate so it fits your breathing.")
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cal.level")
        .accessibilityValue(calibrated ? "calibrated" : "default")
    }
}
