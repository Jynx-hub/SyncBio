import SwiftUI
import SensorBioSDK

@main
struct BridgeApp: App {
    @State private var model: BridgeModel
    @Environment(\.scenePhase) private var scenePhase
    /// The tab last open, so the app comes back to the game if that's where it was.
    @AppStorage("tab") private var savedTab = "bridge"
    /// The tab on screen. Kept in state, not read back from the stored default: a launch argument (`-tab`) overrides
    /// that default, and the app has to know which tab is in front whatever was stored (`BridgeModel.tabChanged`).
    @State private var tab: String

    init() {
        // Before anything touches SB_SDK.shared. The Mac mints production tokens, so this must match.
        SB_SDK.environment = .production
        _model = State(initialValue: BridgeModel())
        _tab = State(initialValue: UserDefaults.standard.string(forKey: "tab") ?? "bridge")
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                BridgeView(model: model, openTab: { tab = $0 })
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
                // One band feeds every tab, and only the tab on screen acts on it (`BridgeModel.tabChanged`).
                .onChange(of: tab, initial: true) { _, tab in
                    savedTab = tab
                    model.tabChanged(tab)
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
