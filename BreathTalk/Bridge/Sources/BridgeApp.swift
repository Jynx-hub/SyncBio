import SwiftUI
import SensorBioSDK

@main
struct BridgeApp: App {
    @State private var model: BridgeModel
    @Environment(\.scenePhase) private var scenePhase
    /// The tab last open, so the app comes back to the game if that's where it was.
    @AppStorage("tab") private var tab = "bridge"

    init() {
        // Before anything touches SB_SDK.shared. The Mac mints production tokens, so this must match.
        SB_SDK.environment = .production
        _model = State(initialValue: BridgeModel())
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                BridgeView(model: model)
                    .tabItem { Label("Bridge", systemImage: "antenna.radiowaves.left.and.right") }
                    .tag("bridge")
                GameView(game: model.game, bridge: model, openCalibrate: { tab = "calibrate" })
                    .tabItem { Label("Game", systemImage: "wind") }
                    .tag("game")
                CalibrationTabView(game: model.game, bridge: model)
                    .tabItem { Label("Calibrate", systemImage: "lungs") }
                    .tag("calibrate")
                ConversationView(model: model.conversation, macConnected: model.macConnected)
                    .tabItem { Label("Conversation", systemImage: "bubble.left.and.bubble.right") }
                    .tag("conversation")
            }
                // Filled symbol + label for the active tab in the breath-dot purple, so the state never relies on
                // color alone.
                .tint(Theme.dot)
                // Figma defines one light palette only.
                .preferredColorScheme(.light)
                // The calibration run takes the band's samples from the game, so it ends when its tab is left (finished
                // or not): the game gets its band pipeline back and restarts, instead of staying parked behind a run
                // nobody is looking at.
                .onChange(of: tab) { _, tab in
                    if tab != "calibrate" { model.game.endCalibration() }
                }
                // The SDK wants its session checked on launch and every return (7.0.0); the Mac logs every change.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    switch phase {
                    case .active: model.phaseChanged(.active)
                    case .inactive: model.phaseChanged(.inactive)
                    case .background: model.phaseChanged(.background)
                    @unknown default: break
                    }
                }
        }
    }
}
