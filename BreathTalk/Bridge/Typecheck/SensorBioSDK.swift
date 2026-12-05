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

    public let reauthenticationRequired = PassthroughSubject<Void, Never>()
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

    @MainActor public func recordActivity(activityName: String, minDuration: TimeInterval) async throws {}
    @MainActor public func recordMeditation(duration: TimeInterval, minDuration: TimeInterval, sessionName: String? = nil,
                                            sessionNameAlreadyExists: Bool = false) async throws {}
    public func finishCurrentRecording() {}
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
