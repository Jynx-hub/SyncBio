import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink

@Suite struct DemoTests {
    private func hello(at: Double, device: String = "iPhone 16") -> SessionLog.Record {
        SessionLog.Record(at: at, message: .hello(device: device, sdk: "7.0.0", code: "042917"))
    }

    private func beats(from start: Double, count: Int) -> [SessionLog.Record] {
        (0..<count).map { i in
            SessionLog.Record(at: start + Double(i) * 0.8, message: .bbi(t: 1_764_900_000_000 + Int64(i) * 800, ms: 800))
        }
    }

    @Test func framesCarryTheSameEventsAsReplay() {
        let records = [hello(at: 0.5)] + beats(from: 1, count: 30)
        let frames = SessionLog.frames(records)
        #expect(frames.count == records.count + 1)
        #expect(frames.flatMap { $0.ticks + $0.events } == SessionLog.events(records))
    }

    @Test func statusLineMatchesLive() {
        var session = LiveSession()
        _ = session.receive(.hello(device: "iPhone 16", sdk: "7.0.0", code: nil), at: 1)
        _ = session.receive(.status(BandStatus(signedIn: true, band: "connected", streaming: true, battery: 42, worn: false)), at: 1.1)
        _ = session.receive(.bbi(t: 1_764_900_000_000, ms: 800), at: 1.2)
        _ = session.receive(.hr(t: 1_764_900_000, bpm: 71), at: 1.3)
        _ = session.receive(.snr(t: 1_764_900_000, db: 9.25), at: 1.4)
        // The same words `breathtalk live` showed before the line moved out of LiveSource.
        #expect(session.statusLine(peer: "192.168.1.5:54012")
                == "iPhone 16 (192.168.1.5:54012) · signed in · band connected, streaming · battery 42% · NOT WORN · 1 beats · 1 HR · HR 71 bpm · SNR 9.2 dB")
        #expect(LiveSession.waitingLine(linkCode: "042917", addressHint: "192.168.1.9")
                == "waiting for the iPhone bridge · link code 042917 · not found? type 192.168.1.9 into the app")
        #expect(LiveSession.waitingLine(linkCode: nil, addressHint: nil) == "waiting for the iPhone bridge")
    }

    @Test func noticesAndStatusMirrorLive() {
        let records = [
            SessionLog.Record(at: 0.4, message: .note(EventNote(name: "link.connected", detail: "192.168.1.5:54012").text)),
            hello(at: 0.5),
            SessionLog.Record(at: 0.6, message: .status(BandStatus(signedIn: true, band: "connected", streaming: true, battery: 80))),
            SessionLog.Record(at: 2, message: .note("event band.connected t=1764900000000")),
            SessionLog.Record(at: 3, message: .note(EventNote(name: "link.disconnected", detail: "wifi lost").text)),
            hello(at: 9),
        ]
        let frames = SessionLog.frames(records)
        #expect(frames[0].notices.isEmpty)
        #expect(frames[0].status == nil)
        #expect(frames[1].notices == ["bridge on iPhone 16 linked (Sensor Bio SDK 7.0.0)"])
        #expect(frames[1].status?.hasPrefix("iPhone 16 (192.168.1.5:54012)") == true)
        #expect(frames[2].status?.contains("battery 80%") == true)
        #expect(frames[3].notices == ["phone: event band.connected t=1764900000000"])
        #expect(frames[4].notices == ["phone disconnected: wifi lost"])
        #expect(frames[4].status == nil)
        #expect(frames[5].status != nil)
        // A recording from before the Mac noted the address says Wi-Fi.
        #expect(SessionLog.frames([hello(at: 1)])[0].status?.hasPrefix("iPhone 16 (Wi-Fi)") == true)
    }
}

@Suite struct DemoCheckTests {
    @Test func syntheticWSaysINeedWater() throws {
        let records = try SessionLog.synthetic("W")
        #expect(records.first?.message == .hello(device: "simulated band", sdk: "7.0.0", code: nil))
        let report = DemoCheck.run(records)
        #expect(report.spoken.map(\.text) == ["I need water"])
        #expect(report.passes)
        let first = try #require(report.firstSymbolAt)
        let settled = try #require(report.settledAt)
        #expect(settled < first)
        if let from = report.suggestedFrom {
            #expect(from > 0 && from < first)
        }
        #expect(report.summary.contains("speaks \"I need water\""))
    }

    @Test func timeShiftKeepsTheResult() throws {
        let records = try SessionLog.synthetic("HI")
        let shifted = SessionLog.shifted(records, by: 100)
        let a = DemoCheck.run(records), b = DemoCheck.run(shifted)
        #expect(a.spoken.map(\.text) == ["hi"])
        #expect(b.spoken.map(\.text) == a.spoken.map(\.text))
        for (x, y) in zip(a.spoken, b.spoken) { #expect(abs(x.at - y.at) < 0.2) }
        #expect(abs((a.firstSymbolAt ?? 0) - (b.firstSymbolAt ?? 0)) < 0.2)
        let times = SessionLog.events(shifted).map { event -> Double in
            switch event {
            case .tick(let t): t
            case .sample(let sample): sample.time
            default: 0
            }
        }
        #expect(times.first! >= 100)
    }

    @Test func aSessionWithNoBeatsFailsTheCheck() {
        let report = DemoCheck.run([SessionLog.Record(at: 1, message: .hello(device: "x", sdk: "7.0.0", code: nil))])
        #expect(!report.passes)
        #expect(report.summary.contains("NEVER SETTLED"))
    }
}
