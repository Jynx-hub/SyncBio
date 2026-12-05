import Foundation

public protocol VocabularyStore: AnyObject {
    func load() -> VocabularyData?
    func save(_ data: VocabularyData) throws
}

/// `vocabulary.json` written atomically. A missing or corrupt file loads as nil, and the caller falls back to the seed list.
public final class JSONVocabularyStore: VocabularyStore {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// `~/Library/Application Support/BreathTalk/vocabulary.json`.
    public static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support")
        return base.appending(path: "BreathTalk/vocabulary.json")
    }

    public func load() -> VocabularyData? {
        guard let bytes = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(VocabularyData.self, from: bytes)
    }

    public func save(_ data: VocabularyData) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(data).write(to: url, options: .atomic)
    }
}

/// Keeps the vocabulary in memory only (tests, simulations).
public final class InMemoryVocabularyStore: VocabularyStore {
    public private(set) var saved: VocabularyData?

    public init(_ initial: VocabularyData? = nil) {
        saved = initial
    }

    public func load() -> VocabularyData? { saved }
    public func save(_ data: VocabularyData) throws { saved = data }
}
