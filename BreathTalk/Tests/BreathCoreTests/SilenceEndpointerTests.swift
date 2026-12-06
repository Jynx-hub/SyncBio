import Foundation
import XCTest
@testable import BreathCore

/// The Conversation tab's end-pointing on synthetic meter frames (50 ms, integer milliseconds so times are exact).
final class SilenceEndpointerTests: XCTestCase {
    /// Feeds `level` every 50 ms over [from, to) ms and returns the last decision (or the first stop).
    @discardableResult
    func feed(_ e: inout SilenceEndpointer, from: Int, to: Int, level: (Int) -> Double) -> SilenceEndpointer.Decision {
        var decision = SilenceEndpointer.Decision.recording
        for ms in stride(from: from, to: to, by: 50) {
            decision = e.push(time: Double(ms) / 1000, level: level(ms))
            if decision != .recording { return decision }
        }
        return decision
    }

    func feed(_ e: inout SilenceEndpointer, from: Int, to: Int, level: Double) -> SilenceEndpointer.Decision {
        feed(&e, from: from, to: to) { _ in level }
    }

    /// Quiet room, then speech from 300 ms through 1000 ms (last loud frame at 1.000 s).
    func spoken() -> SilenceEndpointer {
        var e = SilenceEndpointer()
        XCTAssertEqual(feed(&e, from: 0, to: 300, level: -60), .recording)
        XCTAssertEqual(feed(&e, from: 300, to: 1050, level: -20), .recording)
        XCTAssertTrue(e.speechStarted)
        XCTAssertEqual(e.lastSpeechAt ?? -1, 1.0, accuracy: 1e-9)
        return e
    }

    func testOnePointFourSecondsOfSilenceKeepsRecording() {
        var e = spoken()
        XCTAssertEqual(feed(&e, from: 1050, to: 2450, level: -60), .recording) // last frame at 2.400 s: 1.4 s quiet
    }

    func testOnePointFiveSecondsOfSilenceStops() {
        var e = spoken()
        XCTAssertEqual(feed(&e, from: 1050, to: 2450, level: -60), .recording)
        XCTAssertEqual(e.push(time: 2.5, level: -60), .stop(.silence))
        XCTAssertEqual(e.push(time: 2.55, level: -20), .stop(.silence), "a stop is final")
    }

    func testNoSpeechTimesOutAtSixSeconds() {
        var e = SilenceEndpointer()
        XCTAssertEqual(feed(&e, from: 0, to: 6000, level: -58), .recording)
        XCTAssertEqual(e.push(time: 6.0, level: -58), .stop(.noSpeech))
        XCTAssertFalse(e.speechStarted)
    }

    func testConstantSpeechStopsAtMaxLength() {
        var e = SilenceEndpointer()
        _ = feed(&e, from: 0, to: 200, level: -60)
        // Talking with short gaps between words, never 1.5 s of quiet.
        XCTAssertEqual(feed(&e, from: 200, to: 15_000) { ms in ms % 400 < 300 ? -18 : -55 }, .recording)
        XCTAssertEqual(e.push(time: 15.0, level: -18), .stop(.maxLength))
    }

    func testFanNoiseFromTheStartIsTheFloorNotSpeech() {
        var e = SilenceEndpointer()
        XCTAssertEqual(feed(&e, from: 0, to: 2000, level: -40), .recording)
        XCTAssertFalse(e.speechStarted, "-40 dB fan noise isn't speech")
        XCTAssertEqual(e.floorDB ?? 0, -40, accuracy: 0.5)
        _ = feed(&e, from: 2000, to: 2300, level: -20)
        XCTAssertTrue(e.speechStarted, "-20 dB over the fan is")
    }

    func testFloorRisesWhenAFanComesOn() {
        // Long limits: this is about the floor, not when to stop (the fan's onset does look like speech at first).
        var config = SilenceEndpointer.Config()
        config.silenceToStop = 100
        config.maxDuration = 100
        config.noSpeechTimeout = 100
        var e = SilenceEndpointer(config: config)
        _ = feed(&e, from: 0, to: 1000, level: -60)
        XCTAssertEqual(e.floorDB ?? 0, -60, accuracy: 0.01)
        _ = feed(&e, from: 1000, to: 5000, level: -40)
        XCTAssertGreaterThan(e.floorDB ?? -100, -44, "the floor adapts up to the fan within a few seconds")
        XCTAssertGreaterThan(e.thresholdDB ?? -100, -32, "so the fan alone is no longer loud enough to be speech")
        // And drops straight back down when the room goes quiet.
        _ = e.push(time: 5.0, level: -62)
        XCTAssertEqual(e.floorDB ?? 0, -62, accuracy: 0.01)
    }

    func testASingleClickDoesNotStartSpeech() {
        var e = SilenceEndpointer()
        _ = feed(&e, from: 0, to: 1000, level: -60)
        _ = e.push(time: 1.0, level: -5) // one 50 ms frame
        _ = feed(&e, from: 1050, to: 2000, level: -60)
        XCTAssertFalse(e.speechStarted)
        XCTAssertNil(e.lastSpeechAt)
    }

    func testPausesShorterThanTheLimitDoNotStop() {
        var e = spoken()
        _ = feed(&e, from: 1050, to: 2300, level: -60) // 1.25 s pause
        XCTAssertEqual(feed(&e, from: 2300, to: 2600, level: -22), .recording)
        XCTAssertEqual(feed(&e, from: 2600, to: 4000, level: -60), .recording)
        XCTAssertEqual(e.lastSpeechAt ?? -1, 2.55, accuracy: 1e-9)
    }

    func testFloorHoldsStillDuringLongSpeech() {
        var e = SilenceEndpointer()
        _ = feed(&e, from: 0, to: 500, level: -60)
        _ = feed(&e, from: 500, to: 10_500) { ms in ms % 300 < 200 ? -20 : -57 }
        XCTAssertLessThan(e.floorDB ?? 0, -56, "speech never becomes the floor")
        XCTAssertTrue(e.speechStarted)
    }

    func testDBFS() {
        XCTAssertEqual(SilenceEndpointer.dbfs(rms: 1), 0, accuracy: 1e-9)
        XCTAssertEqual(SilenceEndpointer.dbfs(rms: 0.1), -20, accuracy: 1e-9)
        XCTAssertEqual(SilenceEndpointer.dbfs(rms: 0), -160)
        XCTAssertEqual(SilenceEndpointer.dbfs(rms: .nan), -160)
    }
}
