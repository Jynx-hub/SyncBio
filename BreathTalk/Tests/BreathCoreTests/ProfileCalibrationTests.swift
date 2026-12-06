import Foundation
import Testing
@testable import BreathCore

/// The calibrated cross-off minimum peak saved on a profile: storage and how a run applies it.
@Suite struct ProfileCalibrationTests {
    private func tempStore() -> JSONProfileStore {
        JSONProfileStore(directory: FileManager.default.temporaryDirectory.appending(path: "bt-calib-tests-\(UUID().uuidString)"))
    }

    private func crossOffConfig() -> BreathTalkEngine.Config {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = .crossoff
        config.crossOffMinPeak = CrossOffOptions.defaultMinPeak
        return config
    }

    @Test func roundTripsThroughTheJSONStore() throws {
        let store = tempStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = UserProfile.Entry(sigmaBpm: 1.8, breathPeakBpm: 5)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        try store.save(UserProfile(name: "ana", updated: date, entries: [.beats: entry], crossOffMinPeak: 4.7))
        let loaded = try #require(store.load("ana"))
        #expect(loaded.crossOffMinPeak == 4.7)
        #expect(loaded.entries[.beats] == entry)
        #expect(loaded.version == 1)

        // A calibration-only profile (no σ entry) survives too, and nil isn't written.
        try store.save(UserProfile(name: "bo", updated: date, crossOffMinPeak: 8))
        #expect(store.load("bo")?.crossOffMinPeak == 8)
        try store.save(UserProfile(name: "cy", updated: date))
        let text = try String(contentsOf: try store.url(for: "cy"), encoding: .utf8)
        #expect(!text.contains("crossOffMinPeak"))
        #expect(store.load("cy")?.crossOffMinPeak == nil)
    }

    @Test func oldJSONWithoutTheFieldDecodesNil() throws {
        let json = """
        {"version": 1, "name": "ana", "updated": "2026-12-05T10:00:00Z",
         "entries": {"beats": {"sigmaBpm": 1.8, "labeledDots": 0, "labeledDashes": 0, "runs": 2, "settleCoverage": 0.9}}}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let profile = try decoder.decode(UserProfile.self, from: Data(json.utf8))
        #expect(profile.crossOffMinPeak == nil)
        #expect(profile.entries[.beats]?.runs == 2)
    }

    @Test func appliesWhenNotExplicit() {
        var config = crossOffConfig()
        let profile = UserProfile(name: "ana", crossOffMinPeak: 4.5)
        #expect(profile.applyCrossOffMinPeak(to: &config, explicit: false) == 4.5)
        #expect(config.crossOffMinPeak == 4.5)
    }

    @Test func skippedWhenExplicit() {
        var config = crossOffConfig()
        config.crossOffMinPeak = 7
        let profile = UserProfile(name: "ana", crossOffMinPeak: 4.5)
        #expect(profile.applyCrossOffMinPeak(to: &config, explicit: true) == nil)
        #expect(config.crossOffMinPeak == 7)
    }

    @Test func skippedWhenNotCrossOff() {
        let profile = UserProfile(name: "ana", crossOffMinPeak: 4.5)
        var morse = BreathTalkEngine.Config()
        #expect(profile.applyCrossOffMinPeak(to: &morse, explicit: false) == nil)
        #expect(morse.crossOffMinPeak == nil)
        var scan = BreathTalkEngine.Config()
        scan.mode = .game
        scan.game.select = .scan
        #expect(profile.applyCrossOffMinPeak(to: &scan, explicit: false) == nil)
        #expect(scan.crossOffMinPeak == nil)
    }

    @Test func nilLeavesTheDefault() {
        var config = crossOffConfig()
        #expect(UserProfile(name: "ana").applyCrossOffMinPeak(to: &config, explicit: false) == nil)
        #expect(config.crossOffMinPeak == CrossOffOptions.defaultMinPeak)
    }
}
