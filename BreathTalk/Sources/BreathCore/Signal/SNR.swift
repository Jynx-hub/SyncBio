import Foundation

/// The band's SNR stream. It sends 255 when it has no reading, which is "unknown", not a very good signal.
public enum SNRReading {
    /// What the band sends when it has no reading.
    public static let unknown = 255.0

    public static func isUnknown(_ db: Double) -> Bool { db >= unknown }

    /// "9.2 dB", "unknown" for 255, "–" with no reading at all.
    public static func describe(_ db: Double?) -> String {
        guard let db else { return "–" }
        return isUnknown(db) ? "unknown" : String(format: "%.1f dB", db)
    }
}
