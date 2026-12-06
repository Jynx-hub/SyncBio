import SwiftUI

/// The look from the Figma "End state — iPhone" boards (docs/ui-combination/end-state): one light palette of soft blue
/// cards on a pale screen, purple dots and rose dashes for breaths, and flat 1 pt outlined cards. Figma defines a light
/// mode only, so the app forces light (BridgeApp). Old token names stay as aliases so every call site keeps compiling.
/// Pure SwiftUI: the typecheck runs against macOS.
enum Theme {
    // MARK: Color

    static let bg = Color(themeHex: 0xF8FBFF)
    static let card = Color(themeHex: 0xFFFFFF)
    static let cardStrong = Color(themeHex: 0xEDF5FF)
    static let strokeSubtle = Color(themeHex: 0xDCE7F3)
    static let strokeStrong = Color(themeHex: 0xB5C9DF)
    static let textPrimary = Color(themeHex: 0x24344A)
    static let textSecondary = Color(themeHex: 0x465970)
    static let textTertiary = Color(themeHex: 0x546880)
    static let onAccent = Color(themeHex: 0x25304A)
    static let wordmark = Color(themeHex: 0x446B96)
    static let accent = Color(themeHex: 0xA6C9EF)
    static let accentSoft = Color(themeHex: 0xE2F1FF)
    static let good = Color(themeHex: 0x286451)
    static let goodSoft = Color(themeHex: 0xDCEEE7)
    static let danger = Color(themeHex: 0xA12D4A)
    static let dangerSoft = Color(themeHex: 0xFAD1DB)
    /// Short breath.
    static let dot = Color(themeHex: 0x864C86)
    static let dotSoft = Color(themeHex: 0xECE4F8)
    /// Long breath.
    static let dash = Color(themeHex: 0xA44570)
    static let dashSoft = Color(themeHex: 0xF7D9E7)
    /// Word Waves lane colours, in lane order.
    static let wave: [Color] = [Color(themeHex: 0x7556A0), Color(themeHex: 0xA44570),
                                Color(themeHex: 0x8E4177), Color(themeHex: 0x695C89)]
    /// Ring and progress track.
    static let track = Color(themeHex: 0x986F94, alpha: 0.35)
    static let highlight = Color(themeHex: 0xF5DEE9)
    static let ballFill = Color(themeHex: 0xFFFAFC)
    /// Always paired with `exclamationmark.triangle.fill`, never color alone.
    static let warning = Color(themeHex: 0xB7791F)
    /// The one shadow in the design, for floating overlays only.
    static let overlayShadow = Color(themeHex: 0x24344A, alpha: 0.06)

    // Old names, kept so every call site compiles.
    static let ink = textPrimary
    static let inkMuted = textSecondary
    /// The card color, also the foreground on a dark fill.
    static let paper = card
    static let line = strokeSubtle
    static let hairline = strokeSubtle
    static let borderCrossed = strokeSubtle
    static let disabled = strokeSubtle
    static let textCrossed = textTertiary
    static let fillReading = accentSoft
    static let fillReadingCell = accentSoft
    static let fillJudged = dotSoft
    static let fillCrossed = card

    // MARK: Type

    /// The Figma text styles: font plus tracking (Figma stores tracking as a percent of size; these are points).
    /// Manrope → SF Rounded, Inter → SF.
    enum TextStyle {
        case displayLarge, displayComposer, numericRing, title
        case headline, body, subheadStrong, callout, footnote, caption, overline

        var font: SwiftUI.Font {
            switch self {
            case .displayLarge: .system(size: 34, weight: .bold, design: .rounded)
            case .displayComposer: .system(size: 30, weight: .semibold, design: .rounded)
            case .numericRing: .system(size: 28, weight: .semibold, design: .rounded).monospacedDigit()
            case .title: .system(size: 24, weight: .bold, design: .rounded)
            case .headline: .system(size: 17, weight: .semibold)
            case .body: .system(size: 17)
            case .subheadStrong: .system(size: 15, weight: .semibold)
            case .callout: .system(size: 15)
            case .footnote: .system(size: 13)
            case .caption: .system(size: 12, weight: .medium)
            case .overline: .system(size: 11, weight: .semibold)
            }
        }

        var tracking: CGFloat {
            switch self {
            case .displayLarge: -1.02
            case .displayComposer: -0.6
            case .numericRing: -0.56
            case .title: -0.48
            case .headline, .body: -0.068
            case .subheadStrong, .callout: -0.03
            case .footnote, .caption: 0
            case .overline: 0.66
            }
        }
    }

    enum Font {
        static let displayLarge = TextStyle.displayLarge.font
        static let displayComposer = TextStyle.displayComposer.font
        static let numericRing = TextStyle.numericRing.font
        static let title = TextStyle.title.font
        static let headline = TextStyle.headline.font
        static let body = TextStyle.body.font
        static let subheadStrong = TextStyle.subheadStrong.font
        static let callout = TextStyle.callout.font
        static let footnote = TextStyle.footnote.font
        static let caption = TextStyle.caption.font
        static let overline = TextStyle.overline.font

        // Old names, kept as aliases.
        static let screenTitle = displayLarge
        static let status = body
        static let statusLine = callout
        static let transcript = headline
        static let replyText = headline
        static let optionWord = headline
        static let optionWordCompact = subheadStrong
        static let button = headline
        static let primaryButton = headline
        static let ringNumber = numericRing
        static let ringLabel = caption
        static let sectionLabel = overline
        static let tag = overline
        static let pacedWord = displayLarge
        static let cellBig = SwiftUI.Font.system(size: 19, weight: .bold, design: .rounded)
        static let cellSmall = caption
        static let chip = subheadStrong
        static let chipCompact = caption
        static let capsule = subheadStrong
    }

    // MARK: Spacing

    enum Space {
        static let screenH: CGFloat = 20
        static let cardInset: CGFloat = 16
        static let cardPad: CGFloat = 16
        static let rowGap: CGFloat = 8
        static let rowGapCompact: CGFloat = 5
        static let stripGap: CGFloat = 8
        static let stack: CGFloat = 12
    }

    // MARK: Sizes

    enum Size {
        static let pill: CGFloat = 56
        static let pillCompact: CGFloat = 44
        static let replyCard: CGFloat = 60
        static let phraseCard: CGFloat = 80
        static let codeSlot: CGFloat = 66
        static let badgeDot: CGFloat = 8
        static let iconCircle: CGFloat = 48
        static let checkCircle: CGFloat = 24
        static let segment: CGFloat = 4

        static let ring: CGFloat = 96
        static let menuButton: CGFloat = 44
        static let cellHeight: CGFloat = 64
        static let cellHeightCompact: CGFloat = 52
        static let rowHeight: CGFloat = 56
        static let rowHeightCompact: CGFloat = 40
        static let chip: CGFloat = 30
        static let chipCompact: CGFloat = 24
        static let footerButton: CGFloat = pillCompact
        static let primaryButton: CGFloat = pill
        static let recordButton: CGFloat = 60
        static let pacedCircle: CGFloat = 170
        static let progressBar: CGFloat = 6
    }

    // MARK: Radii

    enum Radius {
        static let card: CGFloat = 22
        static let panel: CGFloat = 28
        static let replyCard: CGFloat = 18
        static let phraseCard: CGFloat = 18
        static let wordChip: CGFloat = 14
        static let suggestion: CGFloat = 16
        static let highlightCard: CGFloat = 20
        static let bubble: CGFloat = 20
        static let bubbleTail: CGFloat = 6
        static let segment: CGFloat = 2

        static let overlay: CGFloat = 24
        static let row: CGFloat = 14
        static let rowCompact: CGFloat = 10
        static let cell: CGFloat = 12
        static let chip: CGFloat = 8
        static let button: CGFloat = 28
        static let primary: CGFloat = 28
        static let tag: CGFloat = 6
    }

    // MARK: Strokes

    enum Stroke {
        static let hairline: CGFloat = 1
        static let selected: CGFloat = 1.5
        static let heavy: CGFloat = 2
        static let overlayBorder: CGFloat = 2
    }
}

private extension Color {
    init(themeHex hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

extension View {
    /// Font plus tracking for one of the design's text styles; overline also goes uppercase.
    func themeType(_ style: Theme.TextStyle) -> some View {
        font(style.font)
            .tracking(style.tracking)
            .textCase(style == .overline ? .uppercase : nil)
    }
}

// MARK: - Morse glyphs

/// One breath: a dot (short inhale) as a circle or a dash (long inhale) as a capsule.
struct MorseGlyph: View {
    enum Kind { case dot, dash }
    enum Size { case s, m, l }
    enum Style { case filled, outline, faded }

    let kind: Kind
    var size: Size = .m
    var style: Style = .filled

    var body: some View {
        let height: CGFloat = switch size { case .s: 8; case .m: 12; case .l: 16 }
        let dashWidth: CGFloat = switch size { case .s: 20; case .m: 30; case .l: 44 }
        let width = kind == .dot ? height : dashWidth
        let color = kind == .dot ? Theme.dot : Theme.dash
        Group {
            if style == .outline {
                Capsule().strokeBorder(color, lineWidth: Theme.Stroke.heavy)
            } else {
                Capsule().fill(color)
            }
        }
        .frame(width: width, height: height)
        .opacity(style == .faded ? 0.3 : 1)
        .accessibilityHidden(true)
    }
}

/// A "." / "-" code drawn as a row of glyphs.
struct MorseCode: View {
    let code: String
    var size: MorseGlyph.Size

    init(_ code: String, size: MorseGlyph.Size = .s) {
        self.code = code
        self.size = size
    }

    var body: some View {
        HStack(spacing: size == .s ? 4 : size == .m ? 6 : 8) {
            ForEach(Array(code.enumerated()), id: \.offset) { _, char in
                if char == "." || char == "·" || char == "•" {
                    MorseGlyph(kind: .dot, size: size)
                } else if char == "-" || char == "–" || char == "—" {
                    MorseGlyph(kind: .dash, size: size)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Countdown ring

/// Countdown ring: track in `track`, arc in `accent` from 12 o'clock with flat ends, value over an optional label.
struct RingTimer: View {
    enum Size { case l, m, s }

    let value: String
    var label: String?
    let fraction: Double
    var size: Size = .m

    var body: some View {
        let side: CGFloat = switch size { case .l: 148; case .m: 96; case .s: 48 }
        let width: CGFloat = switch size { case .l: 9; case .m: 7; case .s: 4.5 }
        ZStack {
            Circle()
                .inset(by: width / 2)
                .stroke(Theme.track, lineWidth: width)
            Circle()
                .inset(by: width / 2)
                .trim(from: 0, to: min(1, max(0, fraction)))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: width, lineCap: .butt))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(value)
                    .themeType(size == .l ? .displayLarge : size == .m ? .numericRing : .subheadStrong)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                if size != .s, let label {
                    Text(label)
                        .themeType(size == .l ? .footnote : .caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .padding(width + 4)
        }
        .frame(width: side, height: side)
        .accessibilityElement(children: .combine)
    }
}

/// The game's countdown in a `RingTimer`: whole seconds left over the model's own label (`beat 2/2`, `settling`, …).
/// Named to stay clear of the file-private `CountdownRing` in PhraseBoardView.swift.
struct ThemeRing: View {
    let countdown: GameModel.Countdown?
    var size: RingTimer.Size = .m

    var body: some View {
        RingTimer(value: countdown.map { "\(Int($0.seconds.rounded(.up)))" } ?? "–",
                  label: countdown?.label,
                  fraction: countdown?.fraction ?? 0,
                  size: size)
    }
}

// MARK: - Signal badge

/// White capsule with a coloured dot and a short state word. Warn and bad add a triangle, so color is never alone.
struct SignalBadge: View {
    enum Level { case good, warn, bad, idle }

    let text: String
    let level: Level

    var body: some View {
        let color: Color = switch level {
        case .good: Theme.good
        case .warn: Theme.warning
        case .bad: Theme.danger
        case .idle: Theme.textTertiary
        }
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: Theme.Size.badgeDot, height: Theme.Size.badgeDot)
            if level == .warn || level == .bad {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(color)
            }
            Text(text)
                .themeType(.caption)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .background(Theme.card, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

// MARK: - Status line

/// One line under the screen header: a small glyph plus 15 pt text. Never shows health readings.
struct StatusLine: View {
    let glyph: String
    let text: String
    var tint: Color = Theme.textTertiary

    init(glyph: String, text: String, tint: Color = Theme.textTertiary) {
        self.glyph = glyph
        self.text = text
        self.tint = tint
    }

    init(_ band: Band) {
        let tint: Color = switch band.level {
        case .good: Theme.good
        case .warn: Theme.warning
        case .bad: Theme.danger
        case .idle: Theme.textTertiary
        }
        self.init(glyph: band.glyph, text: band.text, tint: tint)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: glyph)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(text)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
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

        /// The short word for a `SignalBadge`.
        var badgeText: String {
            switch self {
            case .notConnected: "Not connected"
            case .notStreaming: "Not streaming"
            case .settling: "Settling"
            case .reading: "Reading breaths"
            case .warning: "Check the band"
            case .lowConfidence: "Hard to read"
            case .offWrist: "Off wrist"
            }
        }

        var level: SignalBadge.Level {
            switch self {
            case .notConnected, .notStreaming, .settling: .idle
            case .reading: .good
            case .warning, .lowConfidence: .warn
            case .offWrist: .bad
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

// MARK: - Cards

private struct ThemeCard: ViewModifier {
    let radius: CGFloat
    let heavy: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(Theme.Space.cardPad)
            .background(Theme.card, in: shape)
            .overlay(shape.strokeBorder(heavy ? Theme.accent : Theme.strokeSubtle,
                                        lineWidth: heavy ? Theme.Stroke.selected : Theme.Stroke.hairline))
    }
}

extension View {
    /// Flat white card: radius 22, 1 pt subtle border, 16 padding. `heavy` (a reply round) gives a 1.5 pt accent border.
    func themeCard(heavy: Bool = false) -> some View {
        modifier(ThemeCard(radius: Theme.Radius.card, heavy: heavy))
    }

    /// The Word Waves panel: a card at radius 28.
    func themePanel(heavy: Bool = false) -> some View {
        modifier(ThemeCard(radius: Theme.Radius.panel, heavy: heavy))
    }

    /// Pink highlight card (summary stats, banners).
    func highlightCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.highlightCard, style: .continuous)
        return padding(Theme.Space.cardPad)
            .background(Theme.highlight, in: shape)
            .overlay(shape.strokeBorder(Theme.card.opacity(0.6), lineWidth: Theme.Stroke.hairline))
    }

    /// The pale screen background behind everything, edge to edge.
    func themeScreen() -> some View {
        background(Theme.bg.ignoresSafeArea())
    }

    /// The only shadow in the design, for floating overlays.
    func overlayShadow() -> some View {
        shadow(color: Theme.overlayShadow, radius: 12, y: 4)
    }
}

// MARK: - Buttons

/// Secondary pill: soft blue fill, 1 pt subtle border. Destructive reads red. Disabled keeps its label but goes dashed
/// with 40% text (VoiceOver still says "dimmed").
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
            let shape = Capsule()
            let text = configuration.role == .destructive ? Theme.danger : Theme.textPrimary
            configuration.label
                .themeType(height >= 52 ? .headline : .subheadStrong)
                .foregroundStyle(text.opacity(isEnabled ? 1 : 0.4))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(isEnabled ? (configuration.isPressed ? Theme.accentSoft : Theme.cardStrong) : Theme.card,
                            in: shape)
                .overlay(
                    shape.strokeBorder(isEnabled ? Theme.strokeSubtle : Theme.strokeStrong,
                                       style: StrokeStyle(lineWidth: Theme.Stroke.hairline, dash: isEnabled ? [] : [5, 4]))
                )
                .contentShape(shape)
        }
    }
}

/// The main pill: accent fill, headline text in `onAccent`. Pressed = 85%, disabled = 45% opacity.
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
            let shape = Capsule()
            configuration.label
                .themeType(.headline)
                .foregroundStyle(Theme.onAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(Theme.accent, in: shape)
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
                .contentShape(shape)
        }
    }
}

// MARK: - Beat chips and cells

/// One code chip, drawn as its breath: B and I are dots, H and E are dashes; anything else falls back to the letter.
/// `filled` = an already-judged beat that matched (accent ring); `struck` = crossed-off option (faded, slashed).
struct BeatChip: View {
    let letter: String
    var filled = false
    var struck = false
    var compact = false

    var body: some View {
        let side = compact ? Theme.Size.chipCompact : Theme.Size.chip
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        Group {
            if let kind {
                MorseGlyph(kind: kind, size: compact ? .s : .m)
            } else {
                Text(letter)
                    .font(compact ? Theme.Font.chipCompact : Theme.Font.chip)
                    .foregroundStyle(Theme.textPrimary)
            }
        }
        .opacity(struck ? 0.3 : 1)
        .padding(.horizontal, 4)
        .frame(minWidth: side, minHeight: side)
        .background(Theme.card, in: shape)
        .overlay(shape.strokeBorder(filled && !struck ? Theme.accent : Theme.strokeSubtle,
                                    lineWidth: filled && !struck ? Theme.Stroke.selected : Theme.Stroke.hairline))
        .overlay {
            if struck {
                GeometryReader { proxy in
                    Path { path in
                        path.move(to: CGPoint(x: 4, y: proxy.size.height - 4))
                        path.addLine(to: CGPoint(x: proxy.size.width - 4, y: 4))
                    }
                    .stroke(Theme.textTertiary, style: StrokeStyle(lineWidth: Theme.Stroke.selected, lineCap: .round))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(letter)
    }

    private var kind: MorseGlyph.Kind? {
        switch letter.uppercased() {
        case "B", "I", ".": .dot
        case "H", "E", "-": .dash
        default: nil
        }
    }
}

/// One cell of the beat strip: the open cell is soft blue with an accent border and a filling bottom bar (plus a
/// pulse unless Reduce Motion), the reading cell goes dashed purple, judged cells go lilac, future cells stay white.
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
                    .fill(Theme.accent.opacity(0.35))
                    .scaleEffect(0.35 + 0.6 * min(1, max(0, fraction)))
                    .padding(4)
            }
            VStack(spacing: 2) {
                Text(big).font(Theme.Font.cellBig)
                if !small.isEmpty {
                    Text(small).font(Theme.Font.cellSmall).foregroundStyle(Theme.textTertiary)
                }
            }
            .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, minHeight: compact ? Theme.Size.cellHeightCompact : Theme.Size.cellHeight)
        .background(fill, in: shape)
        .overlay(alignment: .bottom) {
            if state == .open {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Theme.track)
                        Rectangle().fill(Theme.accent)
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
        case .open: Theme.accentSoft
        case .judged: Theme.dotSoft
        case .reading, .future: Theme.card
        }
    }

    @ViewBuilder private func border(_ shape: RoundedRectangle) -> some View {
        switch state {
        case .open: shape.strokeBorder(Theme.accent, lineWidth: Theme.Stroke.heavy)
        case .reading: shape.strokeBorder(Theme.dot, style: StrokeStyle(lineWidth: Theme.Stroke.heavy, dash: [6, 4]))
        case .judged, .future: shape.strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline)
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

/// The breathe-along circle: a track ring, an inner lilac disc that grows from half size (`scale` 0.5…1) and a center
/// word. `arc` (0…1) draws in accent over the ring; `heavy` thickens the disc's outline while a breath forms. With
/// Reduce Motion the disc stays full size and fills from the bottom instead. Shrinks to fit when space is tight.
struct PacedCircle: View {
    let scale: Double
    let word: String
    var arc: Double = 0
    var heavy = false
    var size: CGFloat = Theme.Size.pacedCircle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let ringWidth: CGFloat = 7
        let outline = heavy ? Theme.Stroke.heavy + 1 : Theme.Stroke.selected
        ZStack {
            Circle()
                .inset(by: ringWidth / 2)
                .stroke(Theme.track, lineWidth: ringWidth)
            Circle()
                .inset(by: ringWidth / 2)
                .trim(from: 0, to: min(1, max(0, arc)))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: ringWidth, lineCap: .butt))
                .rotationEffect(.degrees(-90))
            Group {
                if reduceMotion {
                    // How full the breath is, as a level rising from the bottom.
                    let level = min(1, max(0, (scale - 0.5) / 0.5))
                    Circle()
                        .fill(Theme.dotSoft)
                        .overlay {
                            GeometryReader { proxy in
                                Rectangle()
                                    .fill(Theme.dot.opacity(0.18))
                                    .frame(height: proxy.size.height * level)
                                    .frame(maxHeight: .infinity, alignment: .bottom)
                            }
                            .clipShape(Circle())
                        }
                        .overlay(Circle().strokeBorder(Theme.dot, lineWidth: outline))
                } else {
                    Circle()
                        .fill(Theme.dotSoft)
                        .overlay(Circle().strokeBorder(Theme.dot, lineWidth: outline))
                        .scaleEffect(min(1, max(0.3, scale)))
                }
            }
            .padding(ringWidth + 10)
            Text(word)
                .themeType(.displayLarge)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(minWidth: 72, maxWidth: size, minHeight: 72, maxHeight: size)
        .accessibilityHidden(true)
    }
}

/// One step of a start or calibration run, in a capsule. Done = green with a check glyph, active = soft blue with a
/// filled glyph, pending = outline only; state never relies on color.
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
        let fill: Color = switch state {
        case .done: Theme.goodSoft
        case .active: Theme.accentSoft
        case .pending: .clear
        }
        HStack(spacing: 4) {
            Image(systemName: glyph)
                .foregroundStyle(state == .done ? Theme.good : Theme.textPrimary)
            Text(text)
                .fontWeight(state == .pending ? .medium : .semibold)
                .foregroundStyle(state == .pending ? Theme.textSecondary : Theme.textPrimary)
        }
        .font(Theme.Font.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(fill, in: Capsule())
        .overlay(Capsule().strokeBorder(state == .pending ? Theme.strokeStrong : .clear, lineWidth: Theme.Stroke.hairline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text), \(state == .done ? "done" : state == .active ? "now" : "not yet")")
    }
}

/// Progress as a row of 4 pt bars: done in `dot`, the current one at half strength, upcoming in `track`.
/// `current` is the 0-based index of the step in progress (pass `total` when every step is done).
struct StepSegments: View {
    let total: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(total, 0), id: \.self) { index in
                RoundedRectangle(cornerRadius: Theme.Radius.segment, style: .continuous)
                    .fill(index < current ? Theme.dot : index == current ? Theme.dot.opacity(0.5) : Theme.track)
                    .frame(height: Theme.Size.segment)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(min(current + 1, total)) of \(total)")
    }
}

/// The breaths of a run as glyphs: filled before the current one, outlined for the current one, faded after it.
struct StepPips: View {
    let kinds: [MorseGlyph.Kind]
    let current: Int
    var size: MorseGlyph.Size = .l

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(kinds.enumerated()), id: \.offset) { index, kind in
                MorseGlyph(kind: kind, size: size,
                           style: index < current ? .filled : index == current ? .outline : .faded)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Labels

/// `SAID`, `REPLIES`: the overline style.
struct SectionLabel: View {
    let text: String
    var color: Color

    init(_ text: String, color: Color = Theme.textSecondary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .themeType(.overline)
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Small soft-blue tag, like the `AI` tag on a reply.
struct TextTag: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Theme.Font.overline)
            .tracking(Theme.TextStyle.overline.tracking)
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Theme.accentSoft, in: Capsule())
    }
}

/// Soft capsule above a reply-round card (`Reply to “…”` / `Replies`).
struct ReplyCapsule: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .themeType(.subheadStrong)
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Theme.cardStrong, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline))
    }
}

// MARK: - Conversation pieces

/// One message: lilac for "me" (tail bottom-right), white for the partner (tail bottom-left).
struct ChatBubble: View {
    enum Who { case me, partner }

    let text: String
    var meta: String?
    let who: Who
    /// An SF Symbol beside the meta line (the speaker on a reply that was said aloud).
    var glyph: String?

    var body: some View {
        let big = Theme.Radius.bubble
        let tail = Theme.Radius.bubbleTail
        let shape = UnevenRoundedRectangle(topLeadingRadius: big,
                                           bottomLeadingRadius: who == .partner ? tail : big,
                                           bottomTrailingRadius: who == .me ? tail : big,
                                           topTrailingRadius: big,
                                           style: .continuous)
        let alignment: HorizontalAlignment = who == .me ? .trailing : .leading
        VStack(alignment: alignment, spacing: 4) {
            Text(text)
                .themeType(.body)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(who == .me ? .trailing : .leading)
            if let meta, !meta.isEmpty {
                HStack(spacing: 4) {
                    if let glyph {
                        Image(systemName: glyph).font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                    }
                    Text(meta).themeType(.caption)
                }
                .foregroundStyle(who == .me ? Theme.dot : Theme.textTertiary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(who == .me ? Theme.dotSoft : Theme.card, in: shape)
        .frame(maxWidth: .infinity, alignment: who == .me ? .trailing : .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A suggested-reply row: the code in a 66 pt slot, the reply in headline, and a trailing area. The look follows the
/// card's state: white by default, soft blue with an accent border while it's being read, soft blue with a purple
/// border once picked.
struct ReplyCardLayout<Code: View, Content: View, Trailing: View>: View {
    enum Look { case normal, reading, picked }

    var look: Look = .normal
    @ViewBuilder let code: Code
    @ViewBuilder let content: Content
    @ViewBuilder let trailing: Trailing

    init(look: Look = .normal, @ViewBuilder code: () -> Code, @ViewBuilder content: () -> Content,
         @ViewBuilder trailing: () -> Trailing) {
        self.look = look
        self.code = code()
        self.content = content()
        self.trailing = trailing()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.replyCard, style: .continuous)
        HStack(spacing: 14) {
            code
                .frame(width: Theme.Size.codeSlot, alignment: .leading)
                .clipped()
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.replyCard)
        .background(look == .normal ? Theme.card : Theme.accentSoft, in: shape)
        .overlay(shape.strokeBorder(look == .normal ? Theme.strokeSubtle : look == .picked ? Theme.dot : Theme.accent,
                                    lineWidth: look == .normal ? Theme.Stroke.hairline : Theme.Stroke.selected))
    }
}

extension ReplyCardLayout where Code == MorseCode, Content == AnyView, Trailing == AnyView {
    /// The plain form: a "." / "-" code, the reply, and an optional caption such as "2 breaths".
    init(code: String, text: String, trailing: String? = nil, selected: Bool = false) {
        self.init(look: selected ? .reading : .normal) {
            MorseCode(code, size: .m)
        } content: {
            AnyView(Text(text).themeType(.headline).foregroundStyle(Theme.textPrimary))
        } trailing: {
            AnyView(Group {
                if let trailing {
                    Text(trailing)
                        .themeType(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                        .fixedSize()
                }
            })
        }
    }
}

/// A checklist row: a 24 pt circle (green check, outline when pending, pink triangle on a problem) beside a title and
/// a subtitle.
struct CheckRow: View {
    enum State { case done, pending, problem }

    let title: String
    var subtitle: String?
    let state: State

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                switch state {
                case .done:
                    Circle().fill(Theme.goodSoft)
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.good)
                case .pending:
                    Circle().strokeBorder(Theme.strokeStrong, lineWidth: Theme.Stroke.selected)
                case .problem:
                    Circle().fill(Theme.dangerSoft)
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.danger)
                }
            }
            .frame(width: Theme.Size.checkCircle, height: Theme.Size.checkCircle)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .themeType(.subheadStrong)
                    .foregroundStyle(Theme.textPrimary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(state == .done ? "done" : state == .pending ? "not yet" : "needs attention")
    }
}

/// A phrase-board entry: the phrase on top, its Morse shortcut and letter along the bottom.
struct PhraseCard: View {
    let text: String
    var code: String?
    var letter: String?
    var selected = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.phraseCard, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Text(text)
                .themeType(.subheadStrong)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 4)
            HStack {
                if let code { MorseCode(code, size: .s) }
                Spacer(minLength: 4)
                if let letter {
                    Text(letter)
                        .themeType(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .clipped()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.phraseCard, maxHeight: Theme.Size.phraseCard)
        .background(selected ? Theme.accentSoft : Theme.card, in: shape)
        .overlay(shape.strokeBorder(selected ? Theme.accent : Theme.strokeSubtle,
                                    lineWidth: selected ? Theme.Stroke.selected : Theme.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }
}
