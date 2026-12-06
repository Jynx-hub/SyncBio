import Foundation

public struct ProfileNameError: Error, CustomStringConvertible {
    public let name: String
    public var description: String { "profile names are 1–32 of a-z, 0-9, _ and -; got \"\(name)\"" }
}

public protocol ProfileStore: AnyObject {
    func load(_ name: String) -> UserProfile?
    func save(_ profile: UserProfile) throws
    func list() -> [String]
    /// True if there was a profile to delete.
    @discardableResult func delete(_ name: String) throws -> Bool
}

extension ProfileStore {
    /// `name` lowercased, if it's a valid profile name (it becomes a file name).
    public static func validName(_ name: String) throws -> String {
        let lower = name.lowercased()
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789_-")
        guard (1...32).contains(lower.count), lower.allSatisfy(allowed.contains) else { throw ProfileNameError(name: name) }
        return lower
    }
}

/// One `<name>.json` per person, written atomically. A missing, corrupt or newer-version file loads as nil.
public final class JSONProfileStore: ProfileStore {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `~/Library/Application Support/BreathTalk/profiles`, next to the vocabulary; outside the repo.
    public static func defaultDirectory() -> URL {
        URL.applicationSupportDirectory.appending(path: "BreathTalk/profiles")
    }

    public func url(for name: String) throws -> URL {
        directory.appending(path: try Self.validName(name) + ".json")
    }

    public func load(_ name: String) -> UserProfile? {
        guard let url = try? url(for: name), let bytes = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let profile = try? decoder.decode(UserProfile.self, from: bytes),
              profile.version <= UserProfile.currentVersion else { return nil }
        return profile
    }

    public func save(_ profile: UserProfile) throws {
        let url = try url(for: profile.name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(profile).write(to: url, options: .atomic)
    }

    public func list() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return files.filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.sorted()
    }

    @discardableResult
    public func delete(_ name: String) throws -> Bool {
        let url = try url(for: name)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        try FileManager.default.removeItem(at: url)
        return true
    }
}

/// Keeps profiles in memory only (tests).
public final class InMemoryProfileStore: ProfileStore {
    public private(set) var profiles: [String: UserProfile]

    public init(_ profiles: [UserProfile] = []) {
        self.profiles = Dictionary(uniqueKeysWithValues: profiles.map { ($0.name, $0) })
    }

    public func load(_ name: String) -> UserProfile? { profiles[name.lowercased()] }

    public func save(_ profile: UserProfile) throws {
        profiles[try Self.validName(profile.name)] = profile
    }

    public func list() -> [String] { profiles.keys.sorted() }

    @discardableResult
    public func delete(_ name: String) throws -> Bool {
        profiles.removeValue(forKey: try Self.validName(name)) != nil
    }
}
