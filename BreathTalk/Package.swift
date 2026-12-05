// swift-tools-version: 6.0
import PackageDescription

let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "BreathTalk",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "BreathCore", targets: ["BreathCore"]),
        .library(name: "BreathLink", targets: ["BreathLink"]),
        .library(name: "BreathView", targets: ["BreathView"]),
        .executable(name: "breathtalk", targets: ["breathtalk"]),
    ],
    targets: [
        // Breath detection, Morse decoding and the word model. Foundation only, so it moves into the iOS app unchanged.
        .target(name: "BreathCore", swiftSettings: swift5),
        // The link between the iPhone bridge (which holds the band) and the Mac: wire protocol, band clock, the Mac's
        // server, the phone's client, and SDK token minting. Shared by the terminal program and the Bridge app.
        .target(name: "BreathLink", dependencies: ["BreathCore"], swiftSettings: swift5),
        // The `--web` live screen: view model, SSE messages, the loopback HTTP server and the page.
        .target(name: "BreathView", dependencies: ["BreathCore", "BreathLink"], swiftSettings: swift5),
        // macOS terminal front end: sim, keys, replay, sweep, live, fake-bridge, token.
        .executableTarget(name: "breathtalk", dependencies: ["BreathCore", "BreathLink", "BreathView"], swiftSettings: swift5),
        .testTarget(name: "BreathCoreTests", dependencies: ["BreathCore", "BreathLink", "BreathView"], swiftSettings: swift5),
    ]
)
