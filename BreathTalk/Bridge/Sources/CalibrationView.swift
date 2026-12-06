import SwiftUI
import BreathCore

/// The big-breath calibration screen (02 Calibrate): a step header with segments, a ring counting each step, the
/// prompt, a circle to breathe along with (in for 4 s, out for 6 s), glyph pips for Settle → Normal → Big 1 → Big 2 →
/// Big 3, and a "learned so far" card. A good result is saved as soon as it's found; the screen then offers Done or
/// Recalibrate. A failed run that still found a level between normal and big breaths offers Use anyway (saves it),
/// Retry or Cancel; one with no such level keeps 6σ and offers Retry or Cancel.
struct CalibrationView: View {
    var model: CalibrationModel
    /// The band is streaming; without it the screen only says where to start it.
    var streaming: Bool
    /// The level saved before this run (`GameModel.calibratedMinPeak`), for the "learned so far" card.
    var savedLevel: Double? = nil
    var close: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                Spacer().frame(height: 4)
                StepSegments(total: totalSteps, current: currentStep)
                    .accessibilityLabel("Calibration progress")
                    .accessibilityValue("\(Int((model.overallProgress * 100).rounded())) percent")
                if !streaming {
                    Spacer().frame(height: 48)
                    Text("Start streaming the band on the Bridge tab first")
                        .themeType(.title)
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .accessibilityAddTraits(.isHeader)
                } else if let result = model.result {
                    Spacer().frame(height: 40)
                    outcome(result)
                } else {
                    Spacer().frame(height: 24)
                    measuring
                }
            }
            .padding(.horizontal, Theme.Space.screenH)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            buttons
                .padding(.horizontal, Theme.Space.screenH)
                .padding(.top, 12)
                .padding(.bottom, 12)
                .background(Theme.bg)
        }
        .themeScreen()
        // Doesn't run without the band: the steps' timers would run out with no breaths to measure.
        .task(id: streaming) { if streaming { await model.run() } }
        .onChange(of: model.headline) { _, headline in
            if streaming { AccessibilityNotification.Announcement(headline).post() }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Calibration")
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Text("Step \(min(currentStep + 1, totalSteps)) of \(totalSteps)")
                .themeType(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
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

    private func stepLabel(_ index: Int) -> String {
        switch index {
        case 0: "Settle"
        case 1: "Normal"
        default: "Big \(index - 1)"
        }
    }

    // MARK: Measuring

    private var measuring: some View {
        VStack(spacing: 0) {
            ring
            Spacer().frame(height: 20)
            prompt
            Spacer().frame(height: 20)
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let paced = PacedBreath.phase(at: timeline.date)
                PacedCircle(scale: 0.5 + 0.5 * paced.eased, word: paced.inhaling ? "In" : "Out", size: 120)
            }
            .frame(maxWidth: .infinity)
            .themeCard()
            Spacer().frame(height: 16)
            pips
            Spacer().frame(height: 20)
            learnedSoFar
        }
    }

    /// Seconds from the session clock: elapsed while settling, a countdown on every later step.
    private var ring: some View {
        let settling = if case .settling = model.phase { true } else { false }
        let fraction = if let countdown = model.countdown, countdown.total > 0 {
            countdown.fraction
        } else {
            model.overallProgress
        }
        return RingTimer(value: "\(model.timerSeconds)",
                         label: settling ? "elapsed" : "seconds",
                         fraction: fraction,
                         size: .l)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(model.timerCaption)
    }

    private var prompt: some View {
        VStack(spacing: 6) {
            if !model.timerCaption.isEmpty {
                Text(model.timerCaption.uppercased())
                    .themeType(.overline)
                    .foregroundStyle(Theme.dot)
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
            }
            Text(model.headline)
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .accessibilityAddTraits(.isHeader)
            Text(model.hint)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            if let warning = model.warning {
                Label {
                    Text(warning).foregroundStyle(Theme.textPrimary)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                }
                .themeType(.subheadStrong)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var pips: some View {
        let kinds: [MorseGlyph.Kind] = [.dot, .dot] + Array(repeating: .dash, count: model.timing.bigCount)
        let current = currentStep
        let spoken = kinds.indices.map { index in
            "\(stepLabel(index)), \(index < current ? "done" : index == current ? "now" : "not yet")"
        }
        return StepPips(kinds: kinds, current: current, size: .m)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken.joined(separator: "; "))
    }

    /// What the run has found so far. No rates or readings, only the level, the breaths counted and the step.
    private var learnedSoFar: some View {
        let counted = model.bigPeaks.compactMap { $0 }.count
        let level = savedLevel.map { String(format: "%.1fσ", $0) }
            ?? String(format: "Default %.0fσ", CrossOffOptions.defaultMinPeak)
        return HStack(alignment: .top, spacing: 0) {
            stat(level, "Saved level")
            stat("\(counted)/\(model.timing.bigCount)", "Big breaths")
            stat("\(min(currentStep + 1, totalSteps))/\(totalSteps)", "Step")
        }
        .frame(maxWidth: .infinity)
        .highlightCard()
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.highlightCard, style: .continuous)
            .strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .themeType(.title)
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(label)
                .themeType(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Result

    private func outcome(_ result: BigBreathCalibration.Result) -> some View {
        let saved = result.calibrated || model.acceptedSuggestion != nil
        return VStack(spacing: 12) {
            Image(systemName: saved ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 64))
                .foregroundStyle(saved ? Theme.good : Theme.warning)
                .accessibilityHidden(true)
                .padding(.bottom, 8)
            Text(model.headline)
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(model.hint)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            if let reason = model.failureReason {
                Text(reason)
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textTertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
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
