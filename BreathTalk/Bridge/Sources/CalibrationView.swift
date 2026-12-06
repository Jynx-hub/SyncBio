import SwiftUI
import BreathCore

/// The big-breath calibration sheet: one headline, a ring counting down each step, a circle to breathe along with (in
/// for 4 s, out for 6 s), and ticks for Settle → Normal → Big 1 → Big 2 → Big 3. A good result is saved as soon as it's
/// found; the sheet then offers Done or Recalibrate. A failed run that still found a level between normal and big
/// breaths offers Use anyway (saves it), Retry or Cancel; one with no such level keeps 6σ and offers Retry or Cancel.
struct CalibrationView: View {
    var model: CalibrationModel
    /// The band is streaming; without it the sheet only says where to start it.
    var streaming: Bool
    var close: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            header
            Spacer(minLength: 0)
            if !streaming {
                Text("Start streaming the band on the Bridge tab first")
                    .font(Theme.Font.headline)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
            } else if let result = model.result {
                outcome(result)
            } else {
                measuring
            }
            Spacer(minLength: 0)
            buttons
        }
        .padding(.horizontal, Theme.Space.screenH)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        // Doesn't run without the band: the steps' timers would run out with no breaths to measure.
        .task(id: streaming) { if streaming { await model.run() } }
        .onChange(of: model.headline) { _, headline in
            if streaming { AccessibilityNotification.Announcement(headline).post() }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Big-breath level")
                .font(Theme.Font.screenTitle)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            // The ring is the step countdown (normal / big / rest). Settling uses the large elapsed timer below.
            if streaming, let countdown = model.countdown, countdown.total > 0 { ThemeRing(countdown: countdown) }
        }
    }

    // MARK: Measuring

    private var measuring: some View {
        VStack(spacing: 16) {
            progressBar
            if let warning = model.warning {
                Label {
                    Text(warning).foregroundStyle(Theme.ink)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                }
                .font(Theme.Font.statusLine.weight(.semibold))
            }
            Text(model.headline)
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .accessibilityAddTraits(.isHeader)
            if streaming { timer }
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let paced = PacedBreath.phase(at: timeline.date)
                PacedCircle(scale: 0.5 + 0.5 * paced.eased, word: paced.inhaling ? "In" : "Out")
            }
            .layoutPriority(-1)
            Text(model.hint)
                .font(Theme.Font.status)
                .foregroundStyle(Theme.inkMuted)
                .multilineTextAlignment(.center)
            steps
        }
    }

    private var progressBar: some View {
        ProgressView(value: model.overallProgress)
            .tint(Theme.ink)
            .accessibilityLabel("Calibration progress")
            .accessibilityValue("\(Int((model.overallProgress * 100).rounded())) percent")
    }

    /// Seconds from the session clock: elapsed while settling, a countdown on every later step.
    private var timer: some View {
        VStack(spacing: 4) {
            Text("\(model.timerSeconds)")
                .font(.system(size: 72, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.ink)
            Text(model.timerCaption)
                .font(Theme.Font.transcript)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.timerCaption)
    }

    private enum Step: Int, CaseIterable {
        case settle, normal, big1, big2, big3

        var label: String {
            switch self {
            case .settle: "Settle"
            case .normal: "Normal"
            case .big1: "Big 1"
            case .big2: "Big 2"
            case .big3: "Big 3"
            }
        }
    }

    private var currentStep: Step {
        switch model.phase {
        case .settling: .settle
        case .normal: .normal
        case .big(let index, _): Step(rawValue: Step.big1.rawValue + index) ?? .big3
        case .rest(let next, _): Step(rawValue: Step.big1.rawValue + next) ?? .big3
        case .done: .big3
        }
    }

    private var steps: some View {
        let current = currentStep
        return HStack(spacing: 4) {
            ForEach(Step.allCases, id: \.self) { step in
                StepTick(text: step.label,
                         state: step.rawValue < current.rawValue ? .done : step == current ? .active : .pending)
            }
        }
    }

    // MARK: Result

    private func outcome(_ result: BigBreathCalibration.Result) -> some View {
        let saved = result.calibrated || model.acceptedSuggestion != nil
        return VStack(spacing: 16) {
            Image(systemName: saved ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 64))
                .foregroundStyle(saved ? Theme.ink : Theme.warning)
                .accessibilityHidden(true)
            Text(model.headline)
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(model.hint)
                .font(Theme.Font.status)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            if let reason = model.failureReason {
                Text(reason)
                    .font(Theme.Font.statusLine)
                    .foregroundStyle(Theme.inkMuted)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: Buttons

    @ViewBuilder
    private var buttons: some View {
        if let result = model.result, streaming {
            VStack(spacing: 12) {
                if result.calibrated || model.acceptedSuggestion != nil {
                    wide("Done", prominent: true, action: close)
                    wide("Recalibrate", prominent: false) { model.retry() }
                } else if result.suggested != nil {
                    wide("Use anyway", prominent: true) { model.useAnyway() }
                    wide("Retry", prominent: false) { model.retry() }
                    wide("Cancel", prominent: false, action: close)
                } else {
                    wide("Retry", prominent: true) { model.retry() }
                    wide("Cancel", prominent: false, action: close)
                }
            }
        } else {
            wide("Cancel", prominent: false, action: close)
        }
    }

    @ViewBuilder
    private func wide(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        if prominent {
            Button(action: action) { Text(title) }.buttonStyle(PrimaryButtonStyle())
        } else {
            Button(action: action) { Text(title) }.buttonStyle(OutlineButtonStyle(height: 52))
        }
    }
}
