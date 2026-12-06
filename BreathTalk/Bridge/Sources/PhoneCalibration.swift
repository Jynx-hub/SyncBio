import BreathCore
import Foundation

/// The phone's big-breath calibration: the minimum peak (σ) measured for the one person who uses this phone, and which
/// "Big breath at" option the Game tab's menu last picked. Kept in UserDefaults, apart from `PhoneProfile` and its
/// opt-in: a saved calibration is used whether or not the band starts from last time.
enum PhoneCalibration {
    static let minPeakKey = "bigBreathMinPeak"
    static let choiceKey = "bigBreathMinPeakChoice"
    /// What `choiceKey` holds for the calibrated option; a manual one is stored as its σ.
    private static let calibratedChoice = "calibrated"

    /// The saved minimum peak (σ), nil when uncalibrated.
    static var minPeak: Double? {
        UserDefaults.standard.object(forKey: minPeakKey) as? Double
    }

    static func save(_ minPeak: Double) {
        UserDefaults.standard.set(minPeak, forKey: minPeakKey)
    }

    /// Deletes the saved calibration; cross-off goes back to a manual minimum peak.
    static func forget() {
        UserDefaults.standard.removeObject(forKey: minPeakKey)
    }

    /// The last picked option: true for calibrated, or a manual σ. Nil when nothing was ever picked.
    static var choice: (calibrated: Bool, manual: Double?)? {
        get {
            guard let raw = UserDefaults.standard.string(forKey: choiceKey) else { return nil }
            if raw == calibratedChoice { return (true, nil) }
            return Double(raw).map { (false, $0) }
        }
        set {
            guard let newValue else { return UserDefaults.standard.removeObject(forKey: choiceKey) }
            let raw = newValue.calibrated ? calibratedChoice : String(newValue.manual ?? CrossOffOptions.defaultMinPeak)
            UserDefaults.standard.set(raw, forKey: choiceKey)
        }
    }
}
