#if os(macOS)
import Darwin
import Foundation
import Testing
@testable import BreathLink

/// `live` refuses a link port another run holds, naming the pid. Only ephemeral ports here, never 7468.
@Suite struct PortCheckTests {
    @Test func parsesLsofFields() {
        #expect(PortCheck.parse(lsofFields: "") == nil)
        #expect(PortCheck.parse(lsofFields: "p4242\ncbreathtalk\n") == .init(pid: 4242, command: "breathtalk"))
        // Several listeners: the first one is named.
        #expect(PortCheck.parse(lsofFields: "p10\ncone\np11\nctwo\n") == .init(pid: 10, command: "one"))
        let message = PortCheck.inUseMessage(port: 7468, holder: .init(pid: 4242, command: "breathtalk"))
        #expect(message.hasPrefix("port 7468 is already in use by pid 4242 (breathtalk)"))
        #expect(message.contains("--port N"))
        #expect(PortCheck.Holder(pid: nil, command: nil).description == "another process")
    }

    @Test func findsThisProcessOnAPortItListensOn() throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        #expect(fd >= 0)
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        #expect(bound == 0)
        #expect(listen(fd, 1) == 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        let port = UInt16(bigEndian: address.sin_port)
        #expect(port != 0 && port != 7468)
        let holder = try #require(PortCheck.holder(of: port))
        // lsof names us; without lsof the bind probe still says it's taken.
        if let pid = holder.pid { #expect(pid == getpid()) }
    }
}
#endif
