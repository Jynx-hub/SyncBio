import SwiftUI

/// The BreathTalk design system from Figma (file BrYNMssD1Aq2T2ki6pXoRX, Day theme): warm paper surfaces, ink text,
/// a blue **breath** colour for the listening channel (breaths, the primary button, highlights) and an orange **glow**
/// for the person's own voice (the chosen word, the countdown before speaking, "Ready"). Danger is for emergencies
/// only. Interface text is Atkinson Hyperlegible Next, spoken words are Literata, codes are Atkinson Hyperlegible Mono
/// (all bundled in Resources/Fonts; the system font stands in if a font fails to load). The app forces light.
/// Old token names stay as aliases so every call site keeps compiling. Pure SwiftUI: the typecheck runs against macOS.
enum Theme {
    // MARK: Color (DS names)

    static let surface = Color(themeHex: 0xF4F1EB)
    static let surfaceRaised = Color(themeHex: 0xFDFCF9)
    static let surfaceSunken = Color(themeHex: 0xE9E4DB)
    static let inkColor = Color(themeHex: 0x1B2322)
    static let inkMutedColor = Color(themeHex: 0x545E5B)
    static let lineColor = Color(themeHex: 0xD8D1C5)
    static let lineStrong = Color(themeHex: 0x857F74)
    /// The listening channel: breaths, the primary button, highlights, links.
    static let breath = Color(themeHex: 0x2B5788)
    static let onBreath = Color(themeHex: 0xFFFFFF)
    static let breathTint = Color(themeHex: 0xDBE5F0)
    /// The person's own voice: the chosen word, the countdown before speaking, the "ready" cue.
    static let glow = Color(themeHex: 0xA8501C)
    static let onGlow = Color(themeHex: 0xFFFFFF)
    static let glowTint = Color(themeHex: 0xF5E1D2)
    static let signalGood = Color(themeHex: 0x2B6647)
    static let signalWeak = Color(themeHex: 0x7A5D00)
    /// Emergency only (SOS, "No signal"). Never for ordinary errors.
    static let dangerColor = Color(themeHex: 0xB0261B)
    static let onDanger = Color(themeHex: 0xFFFFFF)
    static let focusRing = breath
    static let shadowCard = Color(themeHex: 0x1B2322, alpha: 0.06)

    // MARK: Color (names the views use)

    static let bg = surface
    static let card = surfaceRaised
    static let cardStrong = surfaceSunken
    static let strokeSubtle = lineColor
    static let strokeStrong = lineStrong
    static let textPrimary = inkColor
    static let textSecondary = inkMutedColor
    static let textTertiary = inkMutedColor
    static let onAccent = onBreath
    static let wordmark = breath
    static let accent = breath
    static let accentSoft = breathTint
    static let good = signalGood
    static let goodSoft = Color(themeHex: 0xDCEBE2)
    static let danger = dangerColor
    static let dangerSoft = Color(themeHex: 0xF6D9D5)
    /// The chosen word and anything about to be spoken.
    static let voice = glow
    static let voiceSoft = glowTint
    /// Short breath (dot) and long breath (dash) share the breath colour; their shape tells them apart.
    static let dot = breath
    static let dotSoft = breathTint
    static let dash = breath
    static let dashSoft = breathTint
    /// Word Waves lane colours, in lane order: breath, glow and two ink tones, so lanes stay apart without hue alone.
    static let wave: [Color] = [breath, glow, Color(themeHex: 0x2B6647), Color(themeHex: 0x545E5B)]
    /// Ring and progress track.
    static let track = surfaceSunken
    /// A picked or about-to-be-spoken card.
    static let highlight = glowTint
    static let ballFill = surfaceRaised
    /// Always paired with `exclamationmark.triangle.fill`, never color alone.
    static let warning = signalWeak
    /// The DS card shadow, for floating overlays.
    static let overlayShadow = shadowCard

    // Old names, kept so every call site compiles.
    static let ink = textPrimary
    static let inkMuted = textSecondary
    /// The card color, also the foreground on a dark fill.
    static let paper = card
    static let line = strokeSubtle
    static let hairline = strokeSubtle
    static let borderCrossed = strokeSubtle
    static let disabled = surfaceSunken
    static let textCrossed = textTertiary
    static let fillReading = accentSoft
    static let fillReadingCell = accentSoft
    static let fillJudged = dotSoft
    static let fillCrossed = card

    // MARK: Type

    static let uiFamily = "Atkinson Hyperlegible Next"
    static let voiceFamily = "Literata"
    static let monoFamily = "Atkinson Hyperlegible Mono"

    /// The DS text styles (Interface, Voice and Code groups), mapped onto the names the views already use.
    enum TextStyle {
        case displayLarge, displayComposer, numericRing, title
        case headline, body, subheadStrong, callout, footnote, caption, overline
        /// Voice: the person's words.
        case voiceXL, voiceLarge, voiceMedium

        var font: SwiftUI.Font {
            switch self {
            case .voiceXL: .custom(Theme.voiceFamily, size: 48, relativeTo: .largeTitle).weight(.medium)
            case .voiceLarge, .displayLarge: .custom(Theme.voiceFamily, size: 32, relativeTo: .largeTitle).weight(.medium)
            case .voiceMedium, .displayComposer: .custom(Theme.voiceFamily, size: 24, relativeTo: .title2)
            case .numericRing: .custom(Theme.monoFamily, size: 28, relativeTo: .title).weight(.bold).monospacedDigit()
            case .title: .custom(Theme.uiFamily, size: 28, relativeTo: .title).weight(.bold)
            case .headline: .custom(Theme.uiFamily, size: 20, relativeTo: .headline).weight(.bold)
            case .body: .custom(Theme.uiFamily, size: 18, relativeTo: .body)
            case .subheadStrong: .custom(Theme.uiFamily, size: 16, relativeTo: .subheadline).weight(.bold)
            case .callout: .custom(Theme.uiFamily, size: 16, relativeTo: .callout)
            case .footnote: .custom(Theme.uiFamily, size: 14, relativeTo: .footnote)
            case .caption: .custom(Theme.uiFamily, size: 14, relativeTo: .caption)
            case .overline: .custom(Theme.uiFamily, size: 15, relativeTo: .caption).weight(.bold)
            }
        }

        var tracking: CGFloat {
            switch self {
            case .overline: 1
            default: 0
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
        static let voiceXL = TextStyle.voiceXL.font
        static let voiceLarge = TextStyle.voiceLarge.font
        static let voiceMedium = TextStyle.voiceMedium.font
        /// Code: B/H beat letters, link codes.
        static let code = SwiftUI.Font.custom(Theme.monoFamily, size: 15, relativeTo: .body).weight(.bold)
        static let codeLarge = SwiftUI.Font.custom(Theme.monoFamily, size: 28, relativeTo: .title).weight(.bold)
        /// An SF Symbol sized to sit beside body text.
        static let icon = SwiftUI.Font.system(size: 20, weight: .semibold)
        static let iconLarge = SwiftUI.Font.system(size: 24, weight: .semibold)

        // Old names, kept as aliases.
        static let screenTitle = title
        static let status = body
        static let statusLine = callout
        static let transcript = body
        static let replyText = voiceMedium
        static let optionWord = voiceMedium
        static let optionWordCompact = SwiftUI.Font.custom(Theme.voiceFamily, size: 20, relativeTo: .title3)
        static let button = subheadStrong
        static let primaryButton = SwiftUI.Font.custom(Theme.uiFamily, size: 20, relativeTo: .headline).weight(.bold)
        static let ringNumber = numericRing
        static let ringLabel = caption
        static let sectionLabel = overline
        static let tag = SwiftUI.Font.custom(Theme.uiFamily, size: 12, relativeTo: .caption2).weight(.bold)
        static let pacedWord = voiceLarge
        static let cellBig = code
        static let cellSmall = SwiftUI.Font.custom(Theme.monoFamily, size: 12, relativeTo: .caption).weight(.bold)
        static let chip = code
        static let chipCompact = cellSmall
        static let capsule = subheadStrong
    }

    // MARK: Spacing (DS space-1…8: 4, 8, 12, 16, 24, 32, 48, 64)

    enum Space {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 24
        static let s6: CGFloat = 32
        static let s7: CGFloat = 48
        static let s8: CGFloat = 64

        static let screenH: CGFloat = s5
        static let cardInset: CGFloat = s4
        static let cardPad: CGFloat = s4
        static let rowGap: CGFloat = s2
        static let rowGapCompact: CGFloat = s1
        static let stripGap: CGFloat = s2
        static let stack: CGFloat = s3
        static let section: CGFloat = s6
    }

    // MARK: Sizes

    enum Size {
        /// DS: 48 is the minimum hit target, 64 a bedside button.
        static let hitTarget: CGFloat = 48
        static let bedside: CGFloat = 64
        static let pill: CGFloat = bedside
        static let pillCompact: CGFloat = hitTarget
        static let replyCard: CGFloat = 64
        static let phraseCard: CGFloat = 80
        static let codeSlot: CGFloat = 66
        static let badgeDot: CGFloat = 8
        static let iconCircle: CGFloat = 48
        static let checkCircle: CGFloat = 24
        static let segment: CGFloat = 6

        static let ring: CGFloat = 96
        static let menuButton: CGFloat = 44
        static let cellHeight: CGFloat = 64
        static let cellHeightCompact: CGFloat = 52
        static let rowHeight: CGFloat = 64
        static let rowHeightCompact: CGFloat = 48
        static let chip: CGFloat = 28
        static let chipCompact: CGFloat = 24
        static let footerButton: CGFloat = hitTarget
        static let primaryButton: CGFloat = bedside
        static let holdButton: CGFloat = 76
        static let recordButton: CGFloat = 64
        static let pacedCircle: CGFloat = 200
        static let progressBar: CGFloat = 6
        static let statusRow: CGFloat = 36
    }

    // MARK: Radii (DS radius-sm 6, md 14, lg 24, pill)

    enum Radius {
        static let sm: CGFloat = 6
        static let md: CGFloat = 14
        static let lg: CGFloat = 24

        static let card: CGFloat = lg
        static let panel: CGFloat = lg
        static let replyCard: CGFloat = lg
        static let phraseCard: CGFloat = lg
        static let wordChip: CGFloat = md
        static let suggestion: CGFloat = md
        static let highlightCard: CGFloat = lg
        static let bubble: CGFloat = lg
        static let bubbleTail: CGFloat = sm
        static let segment: CGFloat = 3

        static let overlay: CGFloat = lg
        static let row: CGFloat = lg
        static let rowCompact: CGFloat = md
        static let cell: CGFloat = md
        static let chip: CGFloat = 8
        static let button: CGFloat = md
        static let primary: CGFloat = 18
        static let tag: CGFloat = sm
    }

    // MARK: Strokes

    enum Stroke {
        static let hairline: CGFloat = 1
        static let selected: CGFloat = 1.5
        static let heavy: CGFloat = 2
        static let overlayBorder: CGFloat = 2
        static let focus: CGFloat = 3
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
        case .good: Theme.signalGood
        case .warn: Theme.signalWeak
        case .bad: Theme.danger
        case .idle: Theme.textSecondary
        }
        let bars: Double = switch level { case .good: 1; case .warn: 0.66; case .bad: 0.2; case .idle: 0 }
        HStack(spacing: 6) {
            Image(systemName: level == .warn ? "exclamationmark.triangle.fill" : "cellularbars", variableValue: bars)
                .font(.system(size: 14, weight: .semibold))
                .accessibilityHidden(true)
            Text(text)
                .themeType(.subheadStrong)
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(color)
        .frame(minHeight: Theme.Size.statusRow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("signalBadge")
    }
}

/// The DS BreathPrompt pill: what to do with your breath right now. Ready is glow (your turn to speak), Breathe is the
/// breath fill, Exhale is the breath tint, Not sure is outlined in the weak-signal colour. Always a word, never colour alone.
struct BreathPrompt: View {
    enum Kind { case ready, breathe, exhale, unsure, idle }

    let text: String
    var kind: Kind = .breathe

    var body: some View {
        let (fill, fg, stroke): (Color, Color, Color?) = switch kind {
        case .ready: (Theme.glow, Theme.onGlow, nil)
        case .breathe: (Theme.breath, Theme.onBreath, nil)
        case .exhale: (Theme.breathTint, Theme.breath, Theme.breath)
        case .unsure: (Theme.surfaceRaised, Theme.signalWeak, Theme.signalWeak)
        case .idle: (Theme.surfaceSunken, Theme.textSecondary, nil)
        }
        HStack(spacing: 8) {
            Circle().fill(kind == .ready || kind == .breathe ? Theme.onBreath : fg).frame(width: 10, height: 10)
            Text(text).themeType(.subheadStrong).lineLimit(1).fixedSize()
        }
        .foregroundStyle(fg)
        .padding(.horizontal, Theme.Space.s4)
        .frame(height: Theme.Size.statusRow)
        .background(fill, in: Capsule())
        .overlay { if let stroke { Capsule().strokeBorder(stroke, lineWidth: Theme.Stroke.selected) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("breathPrompt")
    }
}

/// The DS status row at the top of every tab: signal on the left, an optional prompt or action on the right.
struct StatusRow<Trailing: View>: View {
    let band: StatusLine.Band
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Theme.Space.s3) {
            SignalBadge(text: band.badgeText, level: band.level)
            Spacer(minLength: 0)
            trailing
        }
        .frame(minHeight: Theme.Size.statusRow)
    }
}

extension StatusRow where Trailing == EmptyView {
    init(band: StatusLine.Band) { self.init(band: band) { EmptyView() } }
}

/// The DS Banner: a rest/caution note (weak-signal outline), a plain problem (line-strong outline) or the SOS (danger
/// fill). Icon plus title plus one line; an optional trailing action.
struct Banner<Action: View>: View {
    enum Kind { case caution, problem, sos }

    let kind: Kind
    let title: String
    var message: String?
    @ViewBuilder var action: Action

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        HStack(alignment: .top, spacing: Theme.Space.s3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(Theme.Font.icon)
                .foregroundStyle(kind == .sos ? Theme.onDanger : kind == .caution ? Theme.signalWeak : Theme.textSecondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).themeType(.subheadStrong)
                    .foregroundStyle(kind == .sos ? Theme.onDanger : Theme.textPrimary)
                if let message {
                    Text(message).themeType(.footnote)
                        .foregroundStyle(kind == .sos ? Theme.onDanger : Theme.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(.vertical, Theme.Space.s4)
        .padding(.horizontal, Theme.Space.s5 - 4)
        .background(kind == .sos ? Theme.danger : Theme.surfaceRaised, in: shape)
        .overlay {
            if kind != .sos {
                shape.strokeBorder(kind == .caution ? Theme.signalWeak : Theme.lineStrong, lineWidth: Theme.Stroke.heavy)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension Banner where Action == EmptyView {
    init(kind: Kind, title: String, message: String? = nil) {
        self.init(kind: kind, title: title, message: message) { EmptyView() }
    }
}

// MARK: - Status line

/// One line under the screen header: a small glyph plus 16 pt text. Never shows health readings.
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
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(text)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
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
            case .notConnected: "Connect the band on the Bridge tab first."
            case .notStreaming: "The band is paired but not reading breaths yet."
            case .settling: "Settling. Stay still for a few seconds."
            case .reading: "Reading your breaths."
            case .warning(let warning): warning
            case .lowConfidence: "That breath was hard to read. Snug the band and hold still."
            case .offWrist: "The band isn’t on the wrist."
            }
        }

        /// The short word for a `SignalBadge` (DS: Clear · Weak — hold still · No signal).
        var badgeText: String {
            switch self {
            case .notConnected: "No band"
            case .notStreaming: "Not reading"
            case .settling: "Settling"
            case .reading: "Clear"
            case .warning, .lowConfidence: "Weak — hold still"
            case .offWrist: "No signal"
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
            .overlay { if heavy { shape.strokeBorder(Theme.accent, lineWidth: Theme.Stroke.selected) } }
            .shadow(color: Theme.shadowCard, radius: 1, y: 1)
            .shadow(color: Theme.shadowCard, radius: 8, y: 4)
    }
}

extension View {
    /// DS card: surface-raised, radius 24, the DS card shadow, 16 padding. `heavy` adds a 1.5 pt breath border.
    func themeCard(heavy: Bool = false) -> some View {
        modifier(ThemeCard(radius: Theme.Radius.card, heavy: heavy))
    }

    /// The Word Waves panel: the same card.
    func themePanel(heavy: Bool = false) -> some View {
        modifier(ThemeCard(radius: Theme.Radius.panel, heavy: heavy))
    }

    /// The voice card: glow tint with a glow border, for what was (or is about to be) spoken.
    func highlightCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.highlightCard, style: .continuous)
        return padding(Theme.Space.cardPad)
            .background(Theme.glowTint, in: shape)
            .overlay(shape.strokeBorder(Theme.glow, lineWidth: Theme.Stroke.selected))
    }

    /// The warm paper behind everything, edge to edge.
    func themeScreen() -> some View {
        background(Theme.bg.ignoresSafeArea())
    }

    /// The DS card shadow, for floating overlays.
    func overlayShadow() -> some View {
        shadow(color: Theme.overlayShadow, radius: 12, y: 4)
    }
}

// MARK: - Buttons

/// DS Secondary button: surface-raised, 1.5 pt line-strong border, radius 14. Pressed fills breath tint. Disabled goes
/// sunken with muted text (VoiceOver still says "dimmed"). Danger is emergency-only, so destructive roles stay ink.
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
            let shape = RoundedRectangle(cornerRadius: height >= Theme.Size.bedside ? Theme.Radius.primary : Theme.Radius.button,
                                         style: .continuous)
            configuration.label
                .themeType(.subheadStrong)
                .foregroundStyle(isEnabled ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, Theme.Space.s4)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(isEnabled ? (configuration.isPressed ? Theme.breathTint : Theme.surfaceRaised) : Theme.surfaceSunken,
                            in: shape)
                .overlay { if isEnabled { shape.strokeBorder(Theme.lineStrong, lineWidth: Theme.Stroke.selected) } }
                .contentShape(shape)
        }
    }
}

/// DS Primary button, Bedside size by default: breath fill, white bold label, radius 18. Pressed darkens, disabled goes
/// sunken with muted text.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = Theme.Size.primaryButton
    /// The Speak variant (glow): for the action that says something out loud.
    var speak = false

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButton(configuration: configuration, height: height, speak: speak)
    }

    private struct PrimaryButton: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        let speak: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: height >= Theme.Size.bedside ? Theme.Radius.primary : Theme.Radius.button,
                                         style: .continuous)
            configuration.label
                .font(height >= Theme.Size.bedside ? Theme.Font.primaryButton : Theme.Font.subheadStrong)
                .foregroundStyle(isEnabled ? Theme.onBreath : Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, Theme.Space.s5)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(isEnabled ? (speak ? Theme.glow : Theme.breath) : Theme.surfaceSunken, in: shape)
                .overlay(Color.black.opacity(configuration.isPressed ? 0.15 : 0), in: shape)
                .contentShape(shape)
        }
    }
}

/// DS quiet button: breath-coloured text, no fill, 44 pt tall. For rare actions and the tap fallback.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .themeType(.subheadStrong)
            .foregroundStyle(Theme.breath)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .frame(minHeight: Theme.Size.menuButton)
            .contentShape(Rectangle())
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
