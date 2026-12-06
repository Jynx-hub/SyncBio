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

@Suite struct DemoSourceTests {
    private func time(_ event: SourceEvent) -> Double {
        switch event {
        case .tick(let t): t
        case .sample(let sample): sample.time
        default: 0
        }
    }

    private func spoken(_ events: [SourceEvent]) -> [String] {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        return events.flatMap(engine.handle).compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    private func collect(_ source: DemoSource) async -> [SourceEvent] {
        var out: [SourceEvent] = []
        for await event in source.events() { out.append(event) }
        return out
    }

    @Test func playsTheSameAsReplay() async throws {
        let records = try SessionLog.synthetic("W")
        var config = DemoSource.Config()
        config.speed = nil
        let events = await collect(DemoSource(name: "w", records: records, config: config))
        #expect(events == SessionLog.events(records))
    }

    @Test func catchUpIsInstantAndQuiet() async throws {
        let records = try SessionLog.synthetic("W")
        let first = try #require(DemoCheck.run(records).firstSymbolAt)
        var config = DemoSource.Config()
        config.speed = 50
        config.from = first - 10
        let source = DemoSource(name: "w", records: records, config: config)
        let clock = ContinuousClock()
        let began = clock.now
        let events = await collect(source)
        let quiet = try #require(source.quietUntil)
        #expect(abs(quiet - (records[0].at + config.from)) < 1e-9)
        // Only the time after `from` plays at speed: (duration − from) / 50 s, nowhere near the whole recording's.
        let duration = records.last!.at - records[0].at + 20
        let elapsed = clock.now - began
        #expect(elapsed < .seconds((duration - config.from) / 50 + 1.5))
        #expect(events.contains { time($0) < quiet })
        let ticks = events.compactMap { if case .tick(let t) = $0 { t } else { nil } }
        #expect(zip(ticks, ticks.dropFirst()).allSatisfy { $0 < $1 })
        #expect(spoken(events) == ["I need water"])
    }

    @Test func reportsThePhoneAndBandAsFieldsLikeLive() async throws {
        // Each frame carries the link as live's page would show it, unlinking on a disconnect.
        let frames = SessionLog.frames([
            SessionLog.Record(at: 0.4, message: .note(EventNote(name: "link.connected", detail: "192.168.1.5:54012").text)),
            SessionLog.Record(at: 0.5, message: .hello(device: "iPhone 16", sdk: "7.0.0", code: nil)),
            SessionLog.Record(at: 3, message: .note(EventNote(name: "link.disconnected", detail: "wifi lost").text)),
        ])
        #expect(frames.map(\.link.phoneConnected) == [false, true, false, false])
        #expect(frames[1].link.peer == "192.168.1.5:54012")
        #expect(frames[1].link.device == "iPhone 16")

        let records = try SessionLog.synthetic("E")
        var config = DemoSource.Config()
        config.speed = nil
        config.linkCode = "042917"
        let source = DemoSource(name: "e", records: records, config: config)
        #expect(source.linkStatus == LinkStatus(phoneConnected: false, linkCode: "042917"))
        _ = await collect(source)
        var session = LiveSession()
        for record in records { _ = session.receive(record.message, at: record.at) }
        #expect(source.linkStatus == session.linkStatus(peer: "Wi-Fi", linkCode: "042917"))
        #expect(source.linkStatus.device == "simulated band")
        #expect(source.linkStatus.band?.streaming == true)
        #expect(source.linkStatus.beats > 0)
    }

    @Test func waitsForTheKeyThenLooksLikeThePhoneLinking() async throws {
        let records = try SessionLog.synthetic("E")
        var config = DemoSource.Config()
        config.speed = nil
        config.waitForStart = true
        config.holdAtEnd = true
        config.linkCode = "042917"
        let source = DemoSource(name: "e", records: records, config: config)
        #expect(source.label == "live band (iPhone bridge)")
        #expect(source.statusLine == "waiting for the iPhone bridge · link code 042917")
        let stream = source.events()
        var events: [SourceEvent] = []
        var iterator = stream.makeAsyncIterator()
        for _ in 0..<4 { if let event = await iterator.next() { events.append(event) } }
        #expect(events.allSatisfy { if case .tick = $0 { true } else { false } })
        #expect(source.takeNotices().isEmpty)
        let waited = time(events.last!)

        source.begin()
        // The recording plays at once (speed nil), then the hold ticks on past its 20 s tail.
        let tailEnd = waited + config.startDelay + records.last!.at - records[0].at + 20
        var sawBeat = false
        var held = false
        while let event = await iterator.next() {
            events.append(event)
            if case .sample(.bbi) = event { sawBeat = true }
            if case .tick(let t) = event, t > tailEnd + 0.01 { held = true; break }
        }
        #expect(held)
        #expect(sawBeat)
        #expect(source.takeNotices().contains("bridge on simulated band linked (Sensor Bio SDK 7.0.0)"))
        #expect(source.statusLine.hasPrefix("simulated band (Wi-Fi) · signed in · band connected, streaming · battery 80%"))
        // The recording starts after the wait, so engine time never goes back.
        let ticks = events.compactMap { if case .tick(let t) = $0 { t } else { nil } }
        #expect(zip(ticks, ticks.dropFirst()).allSatisfy { $0 < $1 })
        #expect(ticks.first { $0 > waited }! > waited)

        source.stop()
        while await iterator.next() != nil {}
    }
}
