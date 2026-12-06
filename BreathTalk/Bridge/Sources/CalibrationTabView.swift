import BreathCore
import SwiftUI

/// The Calibrate tab: the current big-breath level, band status, and the same calibration run the Game tab's
/// sheet uses (`CalibrationView` and `GameModel`'s session). `@Bindable` on the shared `BridgeModel` is required so a
/// pair or stream started on the Bridge tab updates this screen live.
struct CalibrationTabView: View {
    @Bindable var game: GameModel
    @Bindable var bridge: BridgeModel

    private static let tint = Color(red: 0.36, green: 0.86, blue: 0.62)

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
                Text("Calibrate").font(.title2.bold())
                Spacer()
            }
            Spacer(minLength: 0)
            Image(systemName: "lungs")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(Self.tint)
            Text(levelTitle)
                .font(.system(size: 28, weight: .bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("A short session measures your normal breathing and three big breaths, then sets the level the Game and Conversation tabs use.")
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            bandStatus
            Spacer(minLength: 0)
            Button(action: game.beginCalibration) {
                Text(game.calibratedMinPeak == nil ? "Start" : "Recalibrate")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(!bridge.streaming)
            if game.calibratedMinPeak != nil {
                Button("Forget calibration", role: .destructive, action: game.forgetCalibration)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.06, green: 0.08, blue: 0.14).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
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
            Text("Band connected · streaming")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            VStack(spacing: 10) {
                Button("Start streaming the band") { bridge.startStreaming() }
                    .buttonStyle(.bordered)
                    .disabled(!BandStreamStatus.canStart(connected: bridge.connected, streaming: bridge.streaming))
                Text(BandStreamStatus.showsPairPrompt(connected: bridge.connected, streaming: bridge.streaming)
                     ? "Pair and connect the band on the Bridge tab first."
                     : "Start streaming the band, or do it on the Bridge tab.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}
