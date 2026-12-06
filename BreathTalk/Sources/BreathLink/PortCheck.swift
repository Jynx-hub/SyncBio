#if os(macOS)
import Darwin
import Foundation

/// Who, if anyone, is already listening on a TCP port. `BridgeServer` reuses its local endpoint, so a second `live`
/// run could bind the link port next to one still going and the phone would land on either. Checked before starting;
/// it only reads, and never stops anything. macOS only: it runs `lsof` through `Process`, which iOS doesn't have, and
/// BreathLink is also linked into the Bridge app.
public enum PortCheck {
    public struct Holder: Sendable, Equatable {
        public var pid: Int32?
        public var command: String?

        public init(pid: Int32?, command: String?) {
            self.pid = pid
            self.command = command
        }

        /// "pid 4242 (breathtalk)", or "another process" when the pid can't be read.
        public var description: String {
            guard let pid else { return "another process" }
            return "pid \(pid)" + (command.map { " (\($0))" } ?? "")
        }
    }

    /// The process listening on `port`, or nil when it's free. Asks `lsof` first; without it, tries to bind the port.
    public static func holder(of port: UInt16) -> Holder? {
        if let output = lsof(port) { return parse(lsofFields: output) }
        return bindFails(port) ? Holder(pid: nil, command: nil) : nil
    }

    /// The error a command that binds `port` reports when it's taken. `flag` is the option that picks another port.
    public static func inUseMessage(port: UInt16, holder: Holder, flag: String = "--port") -> String {
        "port \(port) is already in use by \(holder.description): another live, pace or accuracy run is still going. "
            + "Stop it, or pass \(flag) N."
    }

    /// The first listener in `lsof -F pc` output ("p<pid>" then "c<command>" lines), or nil when there's none.
    public static func parse(lsofFields output: String) -> Holder? {
        var holder: Holder?
        for line in output.split(whereSeparator: \.isNewline) {
            guard let tag = line.first else { continue }
            let value = String(line.dropFirst())
            switch tag {
            case "p":
                guard holder == nil else { return holder }
                holder = Holder(pid: Int32(value), command: nil)
            case "c":
                if holder != nil, holder?.command == nil { holder?.command = value }
            default:
                break
            }
        }
        return holder
    }

    /// `lsof`'s listeners on `port`, or nil when it can't run. Empty output means nobody is listening.
    private static func lsof(_ port: UInt16) -> String? {
        let path = "/usr/sbin/lsof"
        guard FileManager.default.isExecutableFile(atPath: path) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["-nP", "-iTCP:\(port)", "-sTCP:LISTEN", "-Fpc"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        // lsof exits 1 when nothing matches, with no output: that is "free", not "can't tell".
        return String(decoding: data, as: UTF8.self)
    }

    /// True when binding `port` on every address fails because it's in use. No address reuse, so a listener that
    /// allowed reuse for itself still blocks it.
    private static func bindFails(_ port: UInt16) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_ANY)
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        return result != 0 && errno == EADDRINUSE
    }
}
#endif
