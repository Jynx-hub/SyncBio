import SwiftUI
import SensorBioSDK

@main
struct BridgeApp: App {
    @State private var model: BridgeModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Before anything touches SB_SDK.shared. The Mac mints production tokens, so this must match.
        SB_SDK.environment = .production
        _model = State(initialValue: BridgeModel())
    }

    var body: some Scene {
        WindowGroup {
            BridgeView(model: model)
                // The SDK wants its session checked on launch and every time the app comes back (7.0.0).
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { model.becameActive() }
                }
        }
    }
}
