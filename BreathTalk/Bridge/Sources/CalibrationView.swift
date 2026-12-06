import SwiftUI
import BreathCore

/// The big-breath calibration run (03 Calibrate): a status row with the time left, step segments (done in breath, the
/// current one in glow), a circle to breathe along with (in for 4 s, out for 6 s) over the prompt, and a "learned so
/// far" card. A good result is saved as soon as it's found; the screen then offers Done. A failed run offers Try again,
/// and Use anyway (saves it) when it still found a level between normal and big breaths.
struct CalibrationView: View {
    var model: CalibrationModel
    /// The band is streaming; without it the run pauses and the screen offers to start it again.
    var streaming: Bool
    /// The band's state, for the status row.
    var band: StatusLine.Band
    var canStartStreaming: Bool
    var startStreaming: () -> Void
    var close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.s4) {
                StatusRow(band: band) {
                    if let timeLeft {
                        Text(timeLeft)
                            .themeType(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .accessibilityLabel(model.timerCaption)
                    }
                }
                VStack(alignment: .leading, spacing: Theme.Space.s3) {
                    segments
                    Text(stepText)
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityIdentifier("cal.step")
                }
                if !streaming {
                    Banner(kind: .problem, title: "The band stopped reading", message: "Start it again to keep going.")
                } else if let result = model.result {
                    outcome(result)
                } else if starting {
                    startingState
                } else {
                    measuring
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.screenH)
            .padding(.top, Theme.Space.s2)
            .padding(.bottom, Theme.Space.s5)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            buttons
                .padding(.horizontal, Theme.Space.screenH)
                .padding(.vertical, Theme.Space.s3)
                .background(Theme.bg)
        }
        .themeScreen()
        // Doesn't run without the band: the steps' timers would run out with no breaths to measure.
        .task(id: streaming) { if streaming { await model.run() } }
        .onChange(of: model.headline) { _, headline in
            if streaming { AccessibilityNotification.Announcement(headline).post() }
        }
    }

    // MARK: Steps

    /// Settle, Normal, then one step per big breath.
    private var totalSteps: Int { 2 + model.timing.bigCount }

    /// 0-based index of the step in progress; `totalSteps` once the run is done.
    private var currentStep: Int {
        switch model.phase {
        case .settling: 0
        case .normal: 1
        case .big(let index, _): min(2 + index, totalSteps - 1)
        case .rest(let next, _): min(2 + next, totalSteps - 1)
        case .done: totalSteps
        }
    }

    private var stepText: String {
        "Breath \(min(currentStep + 1, totalSteps)) of \(totalSteps)"
    }

    /// No tick has reached the session yet: the settle clock hasn't moved.
    private var starting: Bool {
        if case .settling = model.phase { (model.countdown?.seconds ?? 0) == 0 } else { false }
    }

    /// Settling counts up, so it shows the model's caption; every later step shows its seconds left.
    private var timeLeft: String? {
        switch model.phase {
        case .settling: return starting ? nil : model.timerCaption
        case .normal, .big, .rest:
            let seconds = model.timerSeconds
            return seconds >= 60 ? String(format: "%d:%02d left", seconds / 60, seconds % 60) : "\(seconds) s left"
        case .done: return nil
        }
    }

    /// Done steps in breath, the current one in glow, the rest sunken.
    private var segments: some View {
        HStack(spacing: Theme.Space.s2) {
            ForEach(0..<totalSteps, id: \.self) { index in
                RoundedRectangle(cornerRadius: Theme.Radius.segment, style: .continuous)
                    .fill(index < currentStep ? Theme.breath : index == currentStep ? Theme.glow : Theme.surfaceSunken)
                    .frame(height: Theme.Size.segment)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calibration progress")
        .accessibilityValue("\(Int((model.overallProgress * 100).rounded())) percent")
    }

    // MARK: Measuring

    private var startingState: some View {
        VStack(spacing: Theme.Space.s3) {
            ProgressView()
                .tint(Theme.breath)
            Text("Starting…")
                .themeType(.voiceLarge)
                .foregroundStyle(Theme.breath)
                .accessibilityIdentifier("cal.headline")
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Space.s7)
    }

    private var measuring: some View {
        VStack(spacing: Theme.Space.s5) {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let paced = PacedBreath.phase(at: timeline.date)
                PacedCircle(scale: 0.5 + 0.5 * paced.eased, word: paced.inhaling ? "In" : "Out",
                            arc: model.countdown.map { $0.total > 0 ? $0.fraction : 0 } ?? 0)
            }
            .frame(maxWidth: .infinity)
            prompt
            learnedSoFar
        }
    }

    private var prompt: some View {
        VStack(spacing: Theme.Space.s2) {
            Text(model.headline)
                .themeType(.voiceLarge)
                .foregroundStyle(Theme.breath)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("cal.headline")
            Text(model.hint)
                .themeType(.body)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let warning = model.warning {
                Banner(kind: .caution, title: warning)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// What the run has found so far, in words. No rates or readings.
    private var learnedSoFar: some View {
        let counted = model.bigPeaks.compactMap { $0 }.count
        let found = switch counted {
        case 0: "No big breaths found yet"
        case 1: "1 big breath found"
        default: "\(counted) big breaths found"
        }
        return VStack(alignment: .leading, spacing: Theme.Space.s1) {
            Text("Learned so far")
                .themeType(.overline)
                .foregroundStyle(Theme.textSecondary)
            Text(found)
                .themeType(.callout)
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: Result

    private func saved(_ result: BigBreathCalibration.Result) -> Bool {
        result.calibrated || model.acceptedSuggestion != nil
    }

    @ViewBuilder
    private func outcome(_ result: BigBreathCalibration.Result) -> some View {
        if saved(result) {
            VStack(alignment: .leading, spacing: Theme.Space.s2) {
                Text("Saved")
                    .themeType(.overline)
                    .foregroundStyle(Theme.glow)
                Text("Your big-breath level is set.")
                    .themeType(.voiceMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("cal.headline")
                Text(model.hint)
                    .themeType(.callout)
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .highlightCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("cal.result")
            .accessibilityValue("saved")
        } else {
            Banner(kind: .problem, title: model.failureReason ?? model.headline, message: model.hint)
                .accessibilityIdentifier("cal.result")
                .accessibilityValue("failed")
        }
    }

    // MARK: Buttons

    @ViewBuilder
    private var buttons: some View {
        VStack(spacing: Theme.Space.s3) {
            if !streaming {
                Button("Start reading breaths", action: startStreaming)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!canStartStreaming)
                    .accessibilityIdentifier("cal.startStreaming")
                cancel
            } else if let result = model.result {
                if saved(result) {
                    Button("Done", action: close)
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("cal.done")
                    Button("Recalibrate") { model.retry() }
                        .buttonStyle(QuietButtonStyle())
                } else {
                    Button("Try again") { model.retry() }
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("cal.retry")
                    if result.suggested != nil {
                        Button("Use anyway") { model.useAnyway() }
                            .buttonStyle(OutlineButtonStyle())
                            .accessibilityIdentifier("cal.useAnyway")
                    }
                    Button("Cancel", action: close)
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("cal.cancel")
                }
            } else {
                cancel
            }
        }
    }

    private var cancel: some View {
        Button("Cancel", action: close)
            .buttonStyle(OutlineButtonStyle())
            .accessibilityIdentifier("cal.cancel")
    }
}
