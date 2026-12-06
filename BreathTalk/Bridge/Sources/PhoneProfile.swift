import BreathCore
import Foundation

/// The phone keeps one profile, "phone", in its own Application Support: the band starts from the noise level and
/// breath size saved there, and a clean warm-up updates its noise level. Breath size and timing come from the Mac's
/// `breathtalk` runs; the phone only refreshes σ.
enum PhoneProfile {
    static let name = "phone"

    private static var store: JSONProfileStore { JSONProfileStore(directory: JSONProfileStore.defaultDirectory()) }

    static func apply(to config: inout BreathTalkEngine.Config) {
        store.load(name)?.apply(to: &config)
    }

    /// Once `pipeline` has measured its own warm-up, saves σ if the warm-up was clean. True once it has been judged.
    static func update(from pipeline: BreathPipeline) -> Bool {
        let detector = pipeline.detector
        guard detector.measuredSigma != nil else { return false }
        let store = store
        let outcome = ProfileLearner(feature: .inhale).outcome(
            existing: store.load(name), name: name, measuredSigma: detector.measuredSigma,
            coverage: detector.settleCoverage, kind: pipeline.activeSignal.map(ProfileKind.init))
        if case .saved(let profile, _, _, _) = outcome { try? store.save(profile) }
        return true
    }
}
