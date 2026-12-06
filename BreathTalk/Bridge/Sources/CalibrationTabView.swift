import BreathCore
import SwiftUI

/// The Calibrate tab: the current big-breath level, band status, and the same calibration run the Game tab's
/// sheet uses (`CalibrationView` and `GameModel`'s session). `@Bindable` on the shared `BridgeModel` is required so a
/// pair or stream started on the Bridge tab updates this screen live.
struct CalibrationTabView: View {
    @Bindable var game: GameModel
    @Bindable var bridge: BridgeModel

    var body: some View {
        if let calibration = game.calibration {
            CalibrationView(model: calibration, streaming: bridge.streaming, savedLevel: game.calibratedMinPeak,
                            close: game.endCalibration)
        } else {
            idle
        }
    }

    private var idle: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Text("Calibration")
                        .themeType(.title)
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                }
                Spacer().frame(height: 4)
                // Nothing measured yet: every segment is upcoming.
                StepSegments(total: 2 + BigBreathCalibrationSession.Timing().bigCount, current: -1)
                    .accessibilityHidden(true)
                Spacer().frame(height: 24)
                levelCard
                Spacer().frame(height: 16)
                bandStatus
            }
            .padding(.horizontal, Theme.Space.screenH)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                Button(action: game.beginCalibration) {
                    Text(game.calibratedMinPeak == nil ? "Start" : "Recalibrate")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!bridge.streaming)
                if game.calibratedMinPeak != nil {
                    Button("Forget calibration", role: .destructive, action: game.forgetCalibration)
                        .buttonStyle(OutlineButtonStyle(height: 52))
                }
            }
            .padding(.horizontal, Theme.Space.screenH)
            .padding(.vertical, 12)
            .background(Theme.bg)
        }
        .themeScreen()
    }

    private var levelCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "lungs")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.dot)
                .frame(width: Theme.Size.iconCircle, height: Theme.Size.iconCircle)
                .background(Theme.dotSoft, in: Circle())
                .accessibilityHidden(true)
            Text(levelTitle)
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("A short session measures your normal breathing and three big breaths, then sets the level the Game and Conversation tabs use.")
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .themeCard()
    }

    private var levelTitle: String {
        if let peak = game.calibratedMinPeak {
            String(format: "Calibrated %.1fσ — saved", peak)
        } else {
            String(format: "Default %.0fσ", CrossOffOptions.defaultMinPeak)
        }
    }

    @ViewBuilder
    private var bandStatus: some View {
        let band = StatusLine.band(connected: bridge.connected, streaming: bridge.streaming, settling: game.settling,
                                   warning: game.signalWarning, confidence: game.lastConfidence, worn: bridge.worn)
        if bridge.streaming {
            SignalBadge(text: band.badgeText, level: band.level)
                .frame(maxWidth: .infinity)
        } else {
            let caption = BandStreamStatus.showsPairPrompt(connected: bridge.connected, streaming: bridge.streaming)
                ? "Pair and connect the band on the Bridge tab first."
                : "Start streaming the band, or do it on the Bridge tab."
            VStack(spacing: 10) {
                SignalBadge(text: band.badgeText, level: band.level)
                StatusLine(band)
                Button("Start streaming the band") { bridge.startStreaming() }
                    .buttonStyle(OutlineButtonStyle())
                    .disabled(!BandStreamStatus.canStart(connected: bridge.connected, streaming: bridge.streaming))
                // The status line already says it when the band isn't paired; don't print it twice.
                if caption != band.text {
                    Text(caption)
                        .themeType(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }
}
