import Testing
@testable import BreathCore

/// The Game tab's stream controls, including the "Pair and connect the band on the Bridge tab first." prompt.
@Suite struct BandStreamStatusTests {
    @Test func thePairPromptShowsOnlyWhenTheBandIsNotConnectedAndNotStreaming() {
        #expect(BandStreamStatus.showsPairPrompt(connected: false, streaming: false))
        #expect(!BandStreamStatus.showsPairPrompt(connected: true, streaming: false))
        #expect(!BandStreamStatus.showsPairPrompt(connected: false, streaming: true))
        #expect(!BandStreamStatus.showsPairPrompt(connected: true, streaming: true))
    }

    @Test func startIsEnabledOnlyWhenTheBandIsConnectedAndNotAlreadyStreaming() {
        #expect(BandStreamStatus.canStart(connected: true, streaming: false))
        #expect(!BandStreamStatus.canStart(connected: false, streaming: false))
        #expect(!BandStreamStatus.canStart(connected: true, streaming: true))
    }
}
