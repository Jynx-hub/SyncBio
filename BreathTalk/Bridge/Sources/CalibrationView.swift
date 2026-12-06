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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let inhaleSeconds = 4.0
    private static let exhaleSeconds = 6.0
    private static let tint = Color(red: 0.36, green: 0.86, blue: 0.62)

    var body: some View {
        VStack(spacing: 20) {
            header
            Spacer(minLength: 0)
            if !streaming {
                Text("Start streaming the band on the Bridge tab first")
                    .font(.system(size: 26, weight: .bold))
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
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.06, green: 0.08, blue: 0.14).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        // Doesn't run without the band: the steps' timers would run out with no breaths to measure.
        .task(id: streaming) { if streaming { await model.run() } }
        .onChange(of: model.headline) { _, headline in
            if streaming { AccessibilityNotification.Announcement(headline).post() }
        }
    }

    private var header: some View {
        HStack {
            Text("Big-breath level").font(.title2.bold())
            Spacer()
            // The ring is the step countdown (normal / big / rest). Settling uses the large elapsed timer below.
            if streaming, let countdown = model.countdown, countdown.total > 0 { ring(countdown) }
        }
    }

    private func ring(_ countdown: GameModel.Countdown) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.15), lineWidth: 6)
            Circle()
                .trim(from: 0, to: countdown.fraction)
                .stroke(Self.tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(Int(countdown.seconds.rounded(.up)))").font(.title3.bold().monospacedDigit())
                Text(countdown.label).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 66, height: 66)
        .accessibilityElement(children: .combine)
    }

    // MARK: Measuring

    private var measuring: some View {
        VStack(spacing: 18) {
            progressBar
            if let warning = model.warning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            Text(model.headline)
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .accessibilityAddTraits(.isHeader)
            if streaming { timer }
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                pacedCircle(at: timeline.date)
            }
            Text(model.hint)
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            steps
        }
    }

    private var progressBar: some View {
        ProgressView(value: model.overallProgress)
            .tint(Self.tint)
            .accessibilityLabel("Calibration progress")
            .accessibilityValue("\(Int((model.overallProgress * 100).rounded())) percent")
    }

    /// Seconds from the session clock: elapsed while settling, a countdown on every later step.
    private var timer: some View {
        VStack(spacing: 4) {
            Text("\(model.timerSeconds)")
                .font(.system(size: 72, weight: .bold, design: .rounded).monospacedDigit())
            Text(model.timerCaption)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.timerCaption)
    }

    private func pacedCircle(at date: Date) -> some View {
        let cycle = Self.inhaleSeconds + Self.exhaleSeconds
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
        let inhaling = t < Self.inhaleSeconds
        let progress = inhaling ? t / Self.inhaleSeconds : 1 - (t - Self.inhaleSeconds) / Self.exhaleSeconds
        let eased = (1 - cos(.pi * progress)) / 2
        return ZStack {
            Circle().stroke(.white.opacity(0.12), lineWidth: 8)
            if reduceMotion {
                // A slow fill from the bottom instead of the circle growing and shrinking.
                Circle()
                    .fill(Self.tint.opacity(0.45))
                    .mask(alignment: .bottom) {
                        Rectangle().frame(height: 160 * eased)
                    }
                    .padding(8)
            } else {
                Circle()
                    .fill(RadialGradient(colors: [Self.tint.opacity(0.55), Self.tint.opacity(0.15)],
                                         center: .center, startRadius: 0, endRadius: 80))
                    .scaleEffect(0.5 + 0.5 * eased)
                    .padding(8)
            }
            Text(inhaling ? "In" : "Out").font(.system(size: 30, weight: .bold))
        }
        .frame(width: 160, height: 160)
        .accessibilityHidden(true)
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
        return HStack(spacing: 10) {
            ForEach(Step.allCases, id: \.self) { step in
                let done = step.rawValue < current.rawValue
                let active = step == current
                HStack(spacing: 3) {
                    Image(systemName: done ? "checkmark.circle.fill" : active ? "circle.inset.filled" : "circle")
                    Text(step.label).fontWeight(done || active ? .bold : .regular)
                }
                .foregroundStyle(done ? Self.tint : active ? .white : .secondary)
            }
        }
        .font(.caption)
    }

    // MARK: Result

    private func outcome(_ result: BigBreathCalibration.Result) -> some View {
        let saved = result.calibrated || model.acceptedSuggestion != nil
        return VStack(spacing: 16) {
            Image(systemName: saved ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(saved ? Self.tint : .orange)
            Text(model.headline)
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(model.hint)
                .font(.system(size: 17))
                .multilineTextAlignment(.center)
            if let reason = model.failureReason {
                Text(reason)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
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
        let label = Text(title).font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 52)
        if prominent {
            Button(action: action) { label }.buttonStyle(.borderedProminent).tint(.green)
        } else {
            Button(action: action) { label }.buttonStyle(.bordered)
        }
    }
}
