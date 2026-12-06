import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink

/// The offline reply server (`breathcode/breath_language_server.py`, no cloud calls), on a port of its own.
private final class ReplyServer {
    let port: UInt16
    private let process = Process()

    init?() {
        let breathcode = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("breathcode")
        guard FileManager.default.fileExists(atPath: breathcode.appendingPathComponent("breath_language_server.py").path)
        else { return nil }
        port = UInt16.random(in: 30_000...45_000)
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "breath_language_server.py", "--port", "\(port)"]
        process.currentDirectoryURL = breathcode
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
    }

    deinit { process.terminate() }

    /// Waits until it answers.
    func ready() async -> Bool {
        let client = BreathCodeClient(port: port)
        for _ in 0..<50 {
            if (try? await client.state()) != nil { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }
}

/// What the relay sent the phone.
private final class Phone: @unchecked Sendable {
    private let lock = NSLock()
    private var states: [ReplyState] = []
    private var _linked = true
    var linked: Bool {
        get { lock.withLock { _linked } }
        set { lock.withLock { _linked = newValue } }
    }
    var received: [ReplyState] { lock.withLock { states } }
    func send(_ state: ReplyState) -> Bool { lock.withLock { states.append(state) }; return true }
    private var _notes: [String] = []
    var notes: [String] { lock.withLock { _notes } }
    func note(_ text: String) { lock.withLock { _notes.append(text) } }
}

@Suite(.serialized) struct ReplyRelayTests {
    @Test func aMenuReachesThePhoneAndItsBreathsReachTheServer() async throws {
        guard let server = ReplyServer(), await server.ready() else { Issue.record("python3 reply server didn't start"); return }
        let phone = Phone()
        let client = BreathCodeClient(port: server.port)
        let relay = ReplyRelay(client: client, send: { phone.send($0) }, isLinked: { phone.linked }, note: { _ in })

        await relay.poll()
        #expect(phone.received.isEmpty, "no menu yet")

        let menu = try await client.openOfflineMenu(["Water, please.", "Juice, please.", "Neither.", "Later."])
        let id = try #require(menu.menu_id)
        await relay.poll()
        #expect(phone.received.count == 1)
        #expect(phone.received.last?.responses?.map(\.code) == ["..", ".-", "-.", "--"])
        await relay.poll()
        #expect(phone.received.count == 1, "an unchanged menu isn't sent again")

        await relay.feed(menuID: id, eventID: "1", symbol: ".", uncertain: false, signalOK: true)
        await relay.feed(menuID: id, eventID: "2", symbol: ".", uncertain: false, signalOK: true)
        #expect(phone.received.last?.event == "candidate_ready")
        #expect(phone.received.last?.candidate == "Water, please.")
        await relay.feed(menuID: id, eventID: "3", symbol: ".", uncertain: false, signalOK: true)
        #expect(phone.received.last?.confirmedText == "Water, please.")
        let confirmations = phone.received.filter { $0.confirmedText != nil }.count
        await relay.poll()
        #expect(phone.received.filter { $0.confirmedText != nil }.count == confirmations, "a poll never repeats a confirm")
        #expect(phone.received.last?.isOpen == false)
    }

    @Test func anUnsureBreathMakesTheServerStartOver() async throws {
        guard let server = ReplyServer(), await server.ready() else { Issue.record("python3 reply server didn't start"); return }
        let phone = Phone()
        let client = BreathCodeClient(port: server.port)
        let relay = ReplyRelay(client: client, send: { phone.send($0) }, isLinked: { phone.linked }, note: { _ in })
        let id = try #require(try await client.openOfflineMenu(["Yes", "No", "Maybe", "Later"]).menu_id)
        await relay.poll()
        await relay.feed(menuID: id, eventID: "1", symbol: ".", uncertain: true, signalOK: true)
        #expect(phone.received.last?.event == "uncertain_input")
        #expect(phone.received.last?.pattern == "")
    }

    @Test func aMenuPartWayIsntSentToAPhoneThatJustLinked() async throws {
        guard let server = ReplyServer(), await server.ready() else { Issue.record("python3 reply server didn't start"); return }
        let phone = Phone()
        phone.linked = false
        let client = BreathCodeClient(port: server.port)
        let relay = ReplyRelay(client: client, send: { phone.send($0) }, isLinked: { phone.linked }, note: { _ in })
        let id = try #require(try await client.openOfflineMenu(["Yes", "No", "Maybe", "Later"]).menu_id)
        _ = try await client.feed(menuID: id, symbol: ".", uncertain: false, signalOK: true)
        await relay.poll()
        phone.linked = true
        await relay.poll()
        #expect(phone.received.isEmpty, "the phone can't join a pattern part-way")
    }

    @Test func noServerMeansNoMenuAndABreathEndsTheRound() async {
        let phone = Phone()
        // Nothing listens on this port.
        let relay = ReplyRelay(client: BreathCodeClient(port: 1), send: { phone.send($0) }, isLinked: { true }, note: { phone.note($0) })
        await relay.poll()
        await relay.poll()
        #expect(phone.received.isEmpty)
        #expect(phone.notes.count == 1, "said once, not every second")
        await relay.feed(menuID: "m1", eventID: "1", symbol: ".", uncertain: false, signalOK: true)
        #expect(phone.received.map(\.event) == ["relay_ended"], "a breath with no answer ends the round, never retried")
        #expect(phone.received.last?.isOpen == false)
    }
}
