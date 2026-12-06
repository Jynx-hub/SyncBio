import Foundation

struct CLIError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Minimal `--key value` / `--flag` / positional parser.
struct Options {
    private(set) var positional: [String] = []
    private var values: [String: String] = [:]
    private var flags: Set<String> = []
    private var used: Set<String> = []

    /// Flags that take no value.
    static let booleanFlags: Set<String> = ["mute", "plain", "save", "no-save", "toggle", "fast", "local", "no-record",
                                           "game", "challenge", "speak", "web", "no-wait", "check", "no-tag", "hybrid",
                                           "no-replies", "save-profile", "no-save-profile", "inhale-exhale"]

    init(_ args: [String]) throws {
        var i = 0
        while i < args.count {
            let arg = args[i]
            if arg.hasPrefix("--") {
                let key = String(arg.dropFirst(2))
                if let eq = key.firstIndex(of: "=") {
                    values[String(key[..<eq])] = String(key[key.index(after: eq)...])
                } else if Self.booleanFlags.contains(key) || Self.signalFlags.contains(key) {
                    flags.insert(key)
                } else {
                    guard i + 1 < args.count else { throw CLIError("--\(key) needs a value") }
                    values[key] = args[i + 1]
                    i += 1
                }
            } else {
                positional.append(arg)
            }
            i += 1
        }
    }

    mutating func flag(_ name: String) -> Bool {
        used.insert(name)
        return flags.contains(name)
    }

    mutating func string(_ name: String) -> String? {
        used.insert(name)
        return values[name]
    }

    mutating func double(_ name: String) throws -> Double? {
        guard let raw = string(name) else { return nil }
        guard let value = Double(raw) else { throw CLIError("--\(name) wants a number, got \"\(raw)\"") }
        return value
    }

    mutating func int(_ name: String) throws -> Int? {
        guard let raw = string(name) else { return nil }
        guard let value = Int(raw) else { throw CLIError("--\(name) wants a whole number, got \"\(raw)\"") }
        return value
    }

    /// Fails on options nobody asked for, so a typo doesn't pass silently.
    func checkAllUsed() throws {
        let unknown = Set(values.keys).union(flags).subtracting(used)
        guard unknown.isEmpty else {
            throw CLIError("unknown option\(unknown.count > 1 ? "s" : ""): " + unknown.sorted().map { "--\($0)" }.joined(separator: " "))
        }
    }
}
