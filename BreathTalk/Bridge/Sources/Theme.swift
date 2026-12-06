import SwiftUI

/// The look from the Figma wireframes (docs/ui-combination/design-ref): grayscale ink on paper, outlined cards, B/H chips,
/// one status line and a 66 pt countdown ring. Every color is built from `Color.primary` and `.background`, so the design
/// flips with system dark mode. Pure SwiftUI: the typecheck runs against macOS.
enum Theme {
    // MARK: Color

    static let ink = Color.primary
    /// The screen / card color, also the foreground on an ink fill.
    static let paper = BackgroundStyle()
    static let inkMuted = Color.secondary
    static let line = Color.primary.opacity(0.45)
    static let hairline = Color.primary.opacity(0.22)
    static let fillJudged = Color.primary.opacity(0.09)
    static let fillReading = Color.primary.opacity(0.07)
    static let fillReadingCell = Color.primary.opacity(0.13)
    static let fillCrossed = Color.primary.opacity(0.11)
    static let textCrossed = Color.primary.opacity(0.38)
    static let borderCrossed = Color.primary.opacity(0.35)
    static let disabled = borderCrossed
    /// Always paired with `exclamationmark.triangle.fill`, never color alone.
    static let warning = Color.orange

    // MARK: Type

    enum Font {
        static let screenTitle = SwiftUI.Font.system(size: 34, weight: .bold)
        static let optionWord = SwiftUI.Font.system(size: 22, weight: .semibold)
        static let optionWordCompact = SwiftUI.Font.system(size: 16, weight: .semibold)
        static let status = SwiftUI.Font.system(size: 17)
        static let statusLine = SwiftUI.Font.system(size: 15)
        static let headline = SwiftUI.Font.system(size: 26, weight: .bold)
        static let transcript = SwiftUI.Font.system(size: 20, weight: .semibold)
        static let replyText = transcript
        static let pacedWord = SwiftUI.Font.system(size: 34, weight: .bold)
        static let ringNumber = SwiftUI.Font.system(size: 22, weight: .heavy).monospacedDigit()
        static let ringLabel = SwiftUI.Font.system(size: 11, weight: .bold)
        static let cellBig = SwiftUI.Font.system(size: 19, weight: .black)
        static let cellSmall = SwiftUI.Font.system(size: 11, weight: .bold)
        static let chip = SwiftUI.Font.system(size: 15, weight: .heavy)
        static let chipCompact = SwiftUI.Font.system(size: 12, weight: .heavy)
        static let button = SwiftUI.Font.system(size: 15, weight: .semibold)
        static let primaryButton = SwiftUI.Font.system(size: 22, weight: .heavy)
        static let sectionLabel = SwiftUI.Font.system(size: 13, weight: .heavy)
        static let tag = SwiftUI.Font.system(size: 11, weight: .heavy)
        static let capsule = SwiftUI.Font.system(size: 14, weight: .bold)
        static let caption = SwiftUI.Font.system(size: 13)
    }

    // MARK: Spacing

    enum Space {
        static let screenH: CGFloat = 20
        static let cardInset: CGFloat = 16
        static let cardPad: CGFloat = 14
        static let rowGap: CGFloat = 8
        static let rowGapCompact: CGFloat = 5
        static let stripGap: CGFloat = 8
        static let stack: CGFloat = 12
    }

    // MARK: Sizes

    enum Size {
        static let ring: CGFloat = 66
        static let ringStroke: CGFloat = 6
        static let menuButton: CGFloat = 44
        static let cellHeight: CGFloat = 64
        static let cellHeightCompact: CGFloat = 52
        static let rowHeight: CGFloat = 56
        static let rowHeightCompact: CGFloat = 40
        static let chip: CGFloat = 30
        static let chipCompact: CGFloat = 24
        static let footerButton: CGFloat = 44
        static let primaryButton: CGFloat = 56
        static let recordButton: CGFloat = 60
        static let replyCard: CGFloat = 56
        static let pacedCircle: CGFloat = 170
        static let progressBar: CGFloat = 6
    }

    // MARK: Radii

    enum Radius {
        static let card: CGFloat = 20
        static let overlay: CGFloat = 24
        static let row: CGFloat = 14
        static let rowCompact: CGFloat = 10
        static let cell: CGFloat = 12
        static let chip: CGFloat = 8
        static let button: CGFloat = 12
        static let primary: CGFloat = 14
        static let segment: CGFloat = 9
        static let tag: CGFloat = 6
    }

    // MARK: Strokes

    enum Stroke {
        static let hairline: CGFloat = 1.5
        static let heavy: CGFloat = 3
        static let overlayBorder: CGFloat = 2
    }
}

// MARK: - Countdown ring

/// The 66 pt ring: whole seconds left over the model's own label (`beat 2/2`, `settling`, …). Named to stay clear of
/// the file-private `CountdownRing` in PhraseBoardView.swift.
struct ThemeRing: View {
    let countdown: GameModel.Countdown?

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(Theme.fillJudged, lineWidth: Theme.Size.ringStroke)
                Circle()
                    .trim(from: 0, to: countdown?.fraction ?? 0)
                    .stroke(Theme.ink, style: StrokeStyle(lineWidth: Theme.Size.ringStroke, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(countdown.map { "\(Int($0.seconds.rounded(.up)))" } ?? "–")
                    .font(Theme.Font.ringNumber)
                    .foregroundStyle(Theme.ink)
            }
            .frame(width: Theme.Size.ring, height: Theme.Size.ring)
            if let label = countdown?.label {
                Text(label)
                    .font(Theme.Font.ringLabel)
                    .foregroundStyle(Theme.inkMuted)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Status line

/// One line under the screen header: a small glyph plus 15 pt text. Never shows health readings.
struct StatusLine: View {
    let glyph: String
    let text: String
    var tint: Color = Theme.ink

    init(glyph: String, text: String, tint: Color = Theme.ink) {
        self.glyph = glyph
        self.text = text
        self.tint = tint
    }

    init(_ band: Band) {
        self.init(glyph: band.glyph, text: band.text, tint: band.isWarning ? Theme.warning : Theme.ink)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: glyph)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(text)
                .font(Theme.Font.statusLine)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    enum Band: Equatable {
        case notConnected
        case notStreaming
        case settling
        case reading
        case warning(String)
        case lowConfidence(Int)
        case offWrist

        var glyph: String {
            switch self {
            case .notConnected, .notStreaming: "circle"
            case .settling: "circle.lefthalf.filled"
            case .reading: "circle.fill"
            case .warning, .lowConfidence, .offWrist: "exclamationmark.triangle.fill"
            }
        }

        var text: String {
            switch self {
            case .notConnected: "Pair and connect the band on the Bridge tab first."
            case .notStreaming: "Start streaming the band below"
            case .settling: "Band connected · settling…"
            case .reading: "Band connected · reading breaths"
            case .warning(let warning): warning
            case .lowConfidence(let percent): "Last breath was hard to read (\(percent)% sure): snug the band"
            case .offWrist: "Not on the wrist"
            }
        }

        var isWarning: Bool {
            switch self {
            case .warning, .lowConfidence, .offWrist: true
            default: false
            }
        }
    }

    /// Pure: picks the line from state the models already publish.
    /// Priority: worn → warning → not connected → not streaming → settling → low confidence → reading.
    static func band(connected: Bool, streaming: Bool, settling: Bool, warning: String?,
                     confidence: Double?, worn: Bool?) -> Band {
        if worn == false { return .offWrist }
        if let warning { return .warning(warning) }
        if !connected { return .notConnected }
        if !streaming { return .notStreaming }
        if settling { return .settling }
        if let confidence, confidence < 0.5 { return .lowConfidence(Int((confidence * 100).rounded())) }
        return .reading
    }
}

// MARK: - Card

private struct ThemeCard: ViewModifier {
    let heavy: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        content
            .padding(Theme.Space.cardPad)
            .background(Theme.paper, in: shape)
            .overlay(shape.strokeBorder(Theme.ink, lineWidth: heavy ? Theme.Stroke.heavy : Theme.Stroke.hairline))
    }
}

extension View {
    /// Outlined card: paper fill, 20 radius, ink border (3 pt when `heavy`, for a reply round).
    func themeCard(heavy: Bool = false) -> some View {
        modifier(ThemeCard(heavy: heavy))
    }
}

// MARK: - Buttons

/// Footer button: 1.5 ink border. Disabled keeps its label but goes dashed with 40% text (VoiceOver still says "dimmed").
struct OutlineButtonStyle: ButtonStyle {
    var height: CGFloat = Theme.Size.footerButton

    func makeBody(configuration: Configuration) -> some View {
        OutlineButton(configuration: configuration, height: height)
    }

    private struct OutlineButton: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
            // A destructive button (Forget calibration) keeps the outline but reads red, like the system's own.
            let text = configuration.role == .destructive ? Color.red : Theme.ink
            configuration.label
                .font(Theme.Font.button)
                .foregroundStyle(text.opacity(isEnabled ? 1 : 0.4))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(configuration.isPressed ? Theme.fillReading : .clear, in: shape)
                .overlay(
                    shape.strokeBorder(isEnabled ? Theme.ink : Theme.disabled,
                                       style: StrokeStyle(lineWidth: Theme.Stroke.hairline, dash: isEnabled ? [] : [5, 4]))
                )
                .contentShape(shape)
        }
    }
}

/// The big Go button: ink fill, paper text, 22 heavy. Disabled = 35% opacity.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = Theme.Size.primaryButton

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButton(configuration: configuration, height: height)
    }

    private struct PrimaryButton: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.primary, style: .continuous)
            configuration.label
                .font(Theme.Font.primaryButton)
                .foregroundStyle(Theme.paper)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(Theme.ink, in: shape)
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)
                .contentShape(shape)
        }
    }
}

// MARK: - Beat chips and cells

/// One B/H code chip. `filled` = ink background (an already-judged beat that matched); `struck` = crossed-off option.
struct BeatChip: View {
    let letter: String
    var filled = false
    var struck = false
    var compact = false

    var body: some View {
        let side = compact ? Theme.Size.chipCompact : Theme.Size.chip
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        Text(letter)
            .font(compact ? Theme.Font.chipCompact : Theme.Font.chip)
            .strikethrough(struck)
            .foregroundStyle(struck ? AnyShapeStyle(Theme.textCrossed)
                             : filled ? AnyShapeStyle(Theme.paper) : AnyShapeStyle(Theme.ink))
            .frame(width: side, height: side)
            .background(filled && !struck ? AnyShapeStyle(Theme.ink) : AnyShapeStyle(Color.clear), in: shape)
            .overlay(shape.strokeBorder(struck ? Theme.borderCrossed : Theme.ink, lineWidth: Theme.Stroke.hairline))
    }
}

/// One cell of the beat strip: the open cell pulses and fills a bottom bar, the reading cell goes dashed, judged cells
/// go gray, future cells stay outlined. Reduce Motion drops the pulse and keeps the bar.
struct BeatCell: View {
    enum State { case future, open, reading, judged }

    let big: String
    let small: String
    let state: State
    var fraction: Double = 0
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.cell, style: .continuous)
        ZStack {
            if state == .open && !reduceMotion {
                Circle()
                    .fill(Theme.fillJudged)
                    .scaleEffect(0.35 + 0.6 * min(1, max(0, fraction)))
                    .padding(4)
            }
            VStack(spacing: 2) {
                Text(big).font(Theme.Font.cellBig)
                if !small.isEmpty {
                    Text(small).font(Theme.Font.cellSmall).foregroundStyle(Theme.inkMuted)
                }
            }
            .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, minHeight: compact ? Theme.Size.cellHeightCompact : Theme.Size.cellHeight)
        .background(fill, in: shape)
        .overlay(alignment: .bottom) {
            if state == .open {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Theme.fillJudged)
                        Rectangle().fill(Theme.ink)
                            .frame(width: proxy.size.width * min(1, max(0, fraction)))
                    }
                }
                .frame(height: Theme.Size.progressBar)
                .clipShape(shape)
            }
        }
        .overlay(border(shape))
        .clipShape(shape)
        .accessibilityElement(children: .combine)
    }

    private var fill: Color {
        switch state {
        case .reading: Theme.fillReadingCell
        case .judged: Theme.fillJudged
        case .future, .open: .clear
        }
    }

    @ViewBuilder private func border(_ shape: RoundedRectangle) -> some View {
        switch state {
        case .open: shape.strokeBorder(Theme.ink, lineWidth: Theme.Stroke.heavy)
        case .reading: shape.strokeBorder(Theme.ink, style: StrokeStyle(lineWidth: Theme.Stroke.heavy, dash: [6, 4]))
        case .judged: shape.strokeBorder(Theme.hairline, lineWidth: Theme.Stroke.hairline)
        case .future: shape.strokeBorder(Theme.line, lineWidth: Theme.Stroke.hairline)
        }
    }
}

// MARK: - Paced breathing

/// The calm guide cycle shared by the start overlay and the calibration run: in for 4 s, out for 6 s.
enum PacedBreath {
    static let inhaleSeconds = 4.0
    static let exhaleSeconds = 6.0

    /// Where `date` falls in the cycle: whether it's the inhale, and how full the breath is (0…1), eased so it slows
    /// at the top and bottom like the lungs do.
    static func phase(at date: Date) -> (inhaling: Bool, eased: Double) {
        let cycle = inhaleSeconds + exhaleSeconds
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
        let inhaling = t < inhaleSeconds
        let progress = inhaling ? t / inhaleSeconds : 1 - (t - inhaleSeconds) / exhaleSeconds
        return (inhaling, (1 - cos(.pi * progress)) / 2)
    }
}

/// The breathe-along circle: a dashed outer ring, an inner disc that grows from half size (`scale` 0.5…1) and a center
/// word. `arc` (0…1) draws in ink over the ring; `heavy` thickens the disc's outline while a breath forms. With Reduce
/// Motion the disc stays full size and fills from the bottom instead. Shrinks to fit when space is tight.
struct PacedCircle: View {
    let scale: Double
    let word: String
    var arc: Double = 0
    var heavy = false
    var size: CGFloat = Theme.Size.pacedCircle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let ringWidth: CGFloat = 3
        let outline = heavy ? Theme.Stroke.heavy + 1 : Theme.Stroke.hairline
        ZStack {
            Circle()
                .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: ringWidth, dash: [6, 5]))
            Circle()
                .inset(by: ringWidth / 2)
                .trim(from: 0, to: min(1, max(0, arc)))
                .stroke(Theme.ink, style: StrokeStyle(lineWidth: ringWidth + 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Group {
                if reduceMotion {
                    // How full the breath is, as a level rising from the bottom.
                    let level = min(1, max(0, (scale - 0.5) / 0.5))
                    Circle()
                        .fill(Theme.fillJudged)
                        .overlay {
                            GeometryReader { proxy in
                                Rectangle()
                                    .fill(Theme.fillReadingCell)
                                    .frame(height: proxy.size.height * level)
                                    .frame(maxHeight: .infinity, alignment: .bottom)
                            }
                            .clipShape(Circle())
                        }
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: outline))
                } else {
                    Circle()
                        .fill(Theme.fillJudged)
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: outline))
                        .scaleEffect(min(1, max(0.3, scale)))
                }
            }
            .padding(14)
            Text(word)
                .font(Theme.Font.pacedWord)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(minWidth: 72, maxWidth: size, minHeight: 72, maxHeight: size)
        .accessibilityHidden(true)
    }
}

/// One step of a start or calibration run, in an outlined capsule. Done = check glyph and bold, active = filled glyph,
/// pending = outline glyph; state never relies on color.
struct StepTick: View {
    enum State { case pending, active, done }

    let text: String
    let state: State
    /// Shown inside the glyph (`1.circle`); nil uses a plain circle.
    var number: Int?

    var body: some View {
        let glyph = switch state {
        case .done: "checkmark.circle.fill"
        case .active: number.map { "\($0).circle.fill" } ?? "circle.inset.filled"
        case .pending: number.map { "\($0).circle" } ?? "circle"
        }
        HStack(spacing: 4) {
            Image(systemName: glyph)
            Text(text)
                .fontWeight(state == .done ? .bold : state == .active ? .semibold : .regular)
        }
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .overlay(Capsule().strokeBorder(state == .pending ? Theme.line : Theme.ink, lineWidth: Theme.Stroke.hairline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text), \(state == .done ? "done" : state == .active ? "now" : "not yet")")
    }
}

// MARK: - Labels

/// `SAID`, `REPLIES`: 13 heavy uppercase, muted.
struct SectionLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(Theme.Font.sectionLabel)
            .tracking(0.6)
            .foregroundStyle(Theme.inkMuted)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Outlined 11 heavy tag, like the `AI` tag on a reply.
struct TextTag: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Theme.Font.tag)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
                .strokeBorder(Theme.ink, lineWidth: Theme.Stroke.hairline))
    }
}

/// 2 pt ink capsule above a reply-round card (`Reply to “…”` / `Replies`).
struct ReplyCapsule: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Theme.Font.capsule)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: Theme.Stroke.overlayBorder))
    }
}
