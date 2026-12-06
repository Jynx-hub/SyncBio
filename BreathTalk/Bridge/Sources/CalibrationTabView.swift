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
            CalibrationView(model: calibration, streaming: bridge.streaming, close: game.endCalibration)
        } else {
            idle
        }
    }

    private var idle: some View {
        VStack(spacing: 20) {
            HStack {
                Text("Calibrate")
                    .font(Theme.Font.screenTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
            }
            Spacer(minLength: 0)
            Image(systemName: "lungs")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .accessibilityHidden(true)
            Text(levelTitle)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("A short session measures your normal breathing and three big breaths, then sets the level the Game and Conversation tabs use.")
                .font(Theme.Font.status)
                .foregroundStyle(Theme.inkMuted)
                .multilineTextAlignment(.center)
            bandStatus
            Spacer(minLength: 0)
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
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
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
        if bridge.streaming {
            StatusLine(glyph: "circle.fill", text: "Band connected · streaming")
        } else {
            let band = StatusLine.band(connected: bridge.connected, streaming: bridge.streaming, settling: game.settling,
                                       warning: game.signalWarning, confidence: game.lastConfidence, worn: bridge.worn)
            let caption = BandStreamStatus.showsPairPrompt(connected: bridge.connected, streaming: bridge.streaming)
                ? "Pair and connect the band on the Bridge tab first."
                : "Start streaming the band, or do it on the Bridge tab."
            VStack(spacing: 10) {
                StatusLine(band)
                Button("Start streaming the band") { bridge.startStreaming() }
                    .buttonStyle(OutlineButtonStyle())
                    .disabled(!BandStreamStatus.canStart(connected: bridge.connected, streaming: bridge.streaming))
                // The status line already says it when the band isn't paired; don't print it twice.
                if caption != band.text {
                    Text(caption)
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.inkMuted)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }
}
