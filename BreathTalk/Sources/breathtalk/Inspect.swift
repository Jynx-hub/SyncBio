import Foundation
import BreathLink

/// `breathtalk inspect`: one screen on a recorded live session's streams, their gaps, and what happened around them.
enum Inspect {
    static func run(path: String, gap: Double) throws {
        let url = URL(fileURLWithPath: path)
        let records = try SessionLog.read(try String(contentsOf: url, encoding: .utf8))
        guard !records.isEmpty else { throw CLIError("\(url.lastPathComponent) has no messages") }
        print(SessionInspector.report(records, gap: gap).summary(name: url.lastPathComponent), terminator: "")
    }
}
