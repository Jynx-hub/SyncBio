import Foundation

/// Whether the Game tab can start a band stream, or should tell the wearer to pair on the Bridge tab.
///
/// The Game tab and the Bridge tab share one `BridgeModel`. The Game tab must observe that model so these answers
/// update when the band connects there. The conditions are kept here so they can be tested without the iOS views.
public enum BandStreamStatus: Sendable, Equatable {
    /// The Game tab's "Start streaming the band" button is enabled.
    public static func canStart(connected: Bool, streaming: Bool) -> Bool { connected && !streaming }

    /// The Game tab shows "Pair and connect the band on the Bridge tab first."
    public static func showsPairPrompt(connected: Bool, streaming: Bool) -> Bool { !connected && !streaming }
}
