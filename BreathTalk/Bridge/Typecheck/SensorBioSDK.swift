// A stand-in for the parts of SensorBioSDK 7.0.0 the Bridge app uses, copied from the SDK's published interface
// (SDK_INTERFACE.md in github.com/GetSensr-io/mobile_sensorbio_sdk_ios_binary at v7.0.0). It exists only so
// `typecheck.sh` can check the Bridge sources on a Mac without Xcode (the real SDK has no macOS slice). It is never
// built into the app; when the SDK changes, update this from SDK_INTERFACE.md.

import Combine
import Foundation

public class SB_SDK: @unchecked Sendable {
    public static let shared = SB_SDK()

    public enum Environment { case staging, production }
    public static var environment: Environment = .production
    public static var sdkCredentials: SB_SDKCredentials?
    public static let version = "7.0.0"

    @Published public internal(set) var session: SB_Session?
    @Published public internal(set) var pairedDevice: SB_PairedDeviceState?
    @Published public internal(set) var haveDevice = false
    @Published public internal(set) var pairingState: SB_PairingState?
    @Published public internal(set) var connected = false
    @Published public internal(set) var batteryLevel: Int?
    @Published public internal(set) var worn: Bool?
    @Published public internal(set) var isCoherenceAvailable = false

    public let reauthenticationRequired = PassthroughSubject<Void, Never>()
    public let deviceDisconnected = PassthroughSubject<String, Never>()
    public let deviceConnected = PassthroughSubject<Void, Never>()
    public let deviceFullyConfigured = PassthroughSubject<Void, Never>()
    public let coherence = PassthroughSubject<SB_CoherenceReading, Never>()
    public let hr = PassthroughSubject<(Int, Int), Never>()
    public let rr = PassthroughSubject<(Int, Int), Never>()
    public let snr = PassthroughSubject<(Int, Float), Never>()
    public let bbi = PassthroughSubject<(Int64, Int), Never>()
    public let ppg = PassthroughSubject<(Int64, Float), Never>()

    @discardableResult
    public func hydrateSession() async -> SB_HydrateSessionResult { .needsRegistration }
    public func registerUser(userId: String) async throws -> SB_RegisterUserOutcome { .failure(errorCode: "stub") }

    public func beginPairing() {}
    public func selectDevice(_ id: String) {}
    public func endPairing() {}

    public func hapticMotor(pulse: Bool = false, intensity: Int, for seconds: Int) async throws {}
    public func userLED(red: Bool = false, green: Bool = false, blue: Bool = false, blink: Bool = false,
                        for seconds: Int) async throws {}

    @MainActor public func recordActivity(activityName: String, minDuration: TimeInterval) async throws {}
    @MainActor public func recordMeditation(duration: TimeInterval, minDuration: TimeInterval, sessionName: String? = nil,
                                            sessionNameAlreadyExists: Bool = false) async throws {}
    @MainActor public func recordDetailedBiometrics(duration: TimeInterval, minDuration: TimeInterval) async throws {}
    @MainActor public func startCoherence(activityName: String, settings: SB_CoherenceSettings = .default,
                                          duration: TimeInterval = SB_CoherenceSettings.defaultDuration,
                                          minDuration: TimeInterval) async throws {}
    public func endCoherence() {}
    public func finishCurrentRecording() {}
    public var activeRecording: SB_PersistedRecording? { nil }
    @MainActor public func cancelCurrentRecording() {}
}

/// Only what the Bridge reads; the real struct has more fields.
public struct SB_PersistedRecording: Codable, Sendable, Equatable {
    public let startEpochMs: Int64
}

public let sensorBio = SB_SDK.shared

public struct SB_SDKCredentials: Sendable, Equatable {
    public let organizationId: String
    public let sdkToken: String
    public init(organizationId: String, sdkToken: String) {
        self.organizationId = organizationId
        self.sdkToken = sdkToken
    }
}

public struct SB_Session: Sendable {}

public enum SB_HydrateSessionResult: Sendable {
    case signedIn(SB_Session)
    case needsRegistration
}

public enum SB_RegisterUserOutcome: Sendable {
    case success(SB_Session)
    case failure(errorCode: String)
}

public struct SB_BluetoothDeviceType: Equatable, Sendable {
    public var name: String
}

public struct SB_DiscoveredDevice: Equatable, Sendable {
    public var id: String
    public var name: String
    public var deviceType: SB_BluetoothDeviceType
}

public struct SB_PairedDeviceState: Equatable, Sendable {
    public var name: String
    public var type: SB_BluetoothDeviceType
    public var macAddress: String
}

public enum SB_PairingState: Equatable, Sendable {
    case scanning([SB_DiscoveredDevice])
    case connecting(SB_DiscoveredDevice)
    case awaitingConfirmation(SB_DiscoveredDevice)
    case paired(SB_PairedDeviceState)
    case failed(SB_PairingFailure)
}

public enum SB_PairingFailure: Equatable, Sendable {
    case bluetoothOff, scanTimeout, connectTimeout, connectionLost, notConfirmed, deviceUnavailable
}

public enum SB_CoherenceStage: Sendable, Equatable { case collecting, provisional, established }

public enum SB_CoherenceReason: Sendable, Equatable { case learning, rebuilding, waitingFresh, holdSteady, lowVariation, early, active }

public struct SB_CoherenceReading: Sendable, Equatable {
    public let elapsedSeconds: TimeInterval
    public let isReady: Bool
    public let stage: SB_CoherenceStage
    public let reason: SB_CoherenceReason
    public let alignment: Double?
    public let referenceAlignment: Double?
    public let breathsPerMinute: Double?
    public let progress: Double
    public let maturityProgress: Double
    public let variationMs: Double
    public let artifactRatio: Double
    public let acceptedBeats: Int
    public let historySeconds: Double
    public let lastBeatAgeMs: Int?
}

public struct SB_CoherenceSettings: Sendable, Equatable, Codable {
    public var inhaleSeconds: Double = 5
    public var exhaleSeconds: Double = 5
    public var highMin: Double = 0.6
    public var mediumMin: Double = 0.35
    public var displayFullScale: Double = 0.9
    public static let `default` = SB_CoherenceSettings()
    public static let defaultDuration: TimeInterval = 300
}
