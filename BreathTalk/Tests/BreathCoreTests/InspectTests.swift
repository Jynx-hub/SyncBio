import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink

/// `breathtalk inspect`, on small sessions written here (never a real recording).
@Suite struct InspectTests {
    private func status(_ at: Double, streaming: Bool, battery: Int? = 60, worn: Bool? = true, band: String = "connected") -> SessionLog.Record {
        SessionLog.Record(at: at, message: .status(BandStatus(signedIn: true, band: band, streaming: streaming, battery: battery, worn: worn)))
    }

    /// 100 s streaming from 10 s: beats about 1/s with a 10 s hole at 40 s, PPG every 0.08 s with a 5 s hole at 70 s,
    /// heart rate 1/s throughout.
    private func fixture() -> [SessionLog.Record] {
        var records = [SessionLog.Record(at: 0, message: .hello(device: "test phone", sdk: "7.0.0", code: nil)),
                       status(1, streaming: false, battery: 80), status(10, streaming: true, battery: 78)]
        var t = 10.5
        while t < 110 {
            if !(40..<50).contains(t) { records.append(.init(at: t, message: .bbi(t: Int64(t * 1000), ms: 900))) }
            records.append(.init(at: t + 0.01, message: .hr(t: Int64(t), bpm: 66)))
            t += 1
        }
        var p = 10.0
        while p < 110 {
            if !(70..<75).contains(p) { records.append(.init(at: p, message: .ppg(t: Int64((p * 1000).rounded()), value: 1))) }
            p += 0.08
        }
        records.append(status(110, streaming: false, battery: 75))
        return records.sorted { $0.at < $1.at }
    }

    @Test func countsRatesGapsAndCoverage() {
        let report = SessionInspector.report(fixture())
        #expect(report.streamingWindows == [10...110])
        let bbi = report.stream("bbi")!
        #expect(bbi.count == 90)
        #expect(bbi.gaps.count == 1)
        #expect(abs(bbi.gaps[0].start - 39.5) < 1e-9 && abs(bbi.gaps[0].length - 11) < 1e-9)
        #expect(abs(bbi.coverage! - 0.89) < 0.01)
        let ppg = report.stream("ppg")!
        #expect(ppg.gaps.count == 1)
        #expect(abs(ppg.gaps[0].length - 5.04) < 0.05)
        #expect(abs(ppg.rate! - 1 / 0.08) < 1)
        #expect(abs(ppg.coverage! - 0.95) < 0.01)
        let hr = report.stream("hr")!
        #expect(hr.gaps.isEmpty)
        #expect(abs(hr.gapThreshold - 2.5) < 1e-9)  // 2.5 × its 1 s spacing, not every second a gap
        #expect(report.stream("rr")!.count == 0)
        #expect(report.batteryFirst == 80 && report.batteryLast == 75 && report.batteryMin == 75)
        #expect(report.links == 1)
    }

    @Test func countsTheSNRSentinel() {
        let records = [255.0, 255, 9.5, 255, 8.5].enumerated().map { i, db in
            SessionLog.Record(at: Double(i), message: .snr(t: Int64(i), db: db))
        }
        let report = SessionInspector.report(records)
        #expect(report.snrReadings == 5)
        #expect(report.snrSentinels == 3)
        #expect(report.snrMedian == 9)
    }

    @Test func followsBandWornAndLinkChanges() {
        let records = [status(0, streaming: true), status(5, streaming: true, worn: nil),
                       status(8, streaming: true, worn: true, band: "paired, not connected"),
                       SessionLog.Record(at: 9, message: .note(EventNote(name: "link.disconnected", detail: "reset by peer").text)),
                       SessionLog.Record(at: 12, message: .hello(device: "test phone", sdk: "7.0.0", code: nil)),
                       status(20, streaming: false)]
        let texts = SessionInspector.report(records).events.map(\.text)
        #expect(texts == ["band connected, streaming", "worn yes → unknown", "band connected → paired, not connected",
                          "worn unknown → yes", "link.disconnected reset by peer", "phone linked (test phone)",
                          "band paired, not connected → connected", "streaming stopped"])
    }

    @Test func placesPhoneEventsByTheirOwnTimeAndLinesThemUpWithGaps() {
        let epoch: Int64 = 1_764_900_000_000
        var records = fixture()
        // Sent at 45 s on the phone's clock, but it went to the background, so it arrived at 52 s. Another, sent at 30 s,
        // arrived 0.2 s later: that one sets the phone's clock offset.
        records.append(.init(at: 30.2, message: .note(EventNote(name: "app.inactive", phoneMs: epoch + 30_000).text)))
        records.append(.init(at: 52, message: .note(EventNote(name: "app.background", phoneMs: epoch + 41_000).text)))
        records.sort { $0.at < $1.at }
        let report = SessionInspector.report(records)
        let background = report.events.first { $0.text == "app.background" }!
        #expect(abs(background.at - 41.2) < 1e-6)
        let gap = report.stream("bbi")!.gaps[0]
        #expect(gap.nearby.map(\.text) == ["app.background"])
        // The one-screen summary shows it next to the gap.
        let summary = report.summary(name: "fixture.ndjson")
        #expect(summary.contains("bbi"))
        #expect(summary.contains("app.background @41.2"))
    }

    @Test func eventNotesReadBackAndOtherNotesStayNotes() {
        let note = EventNote(name: "recording.start", phoneMs: 123, detail: "mode=coherence")
        #expect(note.text == "event recording.start t=123 mode=coherence")
        #expect(EventNote(note.text) == note)
        #expect(EventNote("event band.connected") == EventNote(name: "band.connected"))
        #expect(EventNote("Signed in") == nil)
        let report = SessionInspector.report([.init(at: 1, message: .note("Signed in"))])
        #expect(report.events.map(\.text) == ["note: Signed in"])
        #expect(SessionInspector.report([]).streams.allSatisfy { $0.count == 0 })
    }
}
