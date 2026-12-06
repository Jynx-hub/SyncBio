import Foundation

/// The phone and the band, as fields rather than one line: for screens that draw their own status (the `--web` page).
public struct LinkStatus: Codable, Sendable, Equatable {
    public var phoneConnected: Bool
    /// The phone's name, from its `hello`.
    public var device: String?
    /// Where the phone connected from.
    public var peer: String?
    /// The code a phone must send; shown while waiting.
    public var linkCode: String?
    /// An address to type into the app when Bonjour can't find the Mac.
    public var addressHint: String?
    public var band: BandStatus?
    public var beats: Int
    public var hrSamples: Int
    public var lastHR: Int?
    public var lastSNR: Double?

    public init(phoneConnected: Bool, device: String? = nil, peer: String? = nil, linkCode: String? = nil,
                addressHint: String? = nil, band: BandStatus? = nil, beats: Int = 0, hrSamples: Int = 0,
                lastHR: Int? = nil, lastSNR: Double? = nil) {
        self.phoneConnected = phoneConnected
        self.device = device
        self.peer = peer
        self.linkCode = linkCode
        self.addressHint = addressHint
        self.band = band
        self.beats = beats
        self.hrSamples = hrSamples
        self.lastHR = lastHR
        self.lastSNR = lastSNR
    }
}
