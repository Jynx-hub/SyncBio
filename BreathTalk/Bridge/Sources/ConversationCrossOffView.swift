import SwiftUI
import BreathCore

/// The Conversation tab's breath / hold panel, in the DS reply look: each reply card as a PhraseCard row with its code of
/// beats on the right, the round's status, and Start and Reset. Cards whose code no longer matches are struck through and
/// fade. Tapping a card is the fallback pick; every pick goes through the model's `choose`, which sends `/pick` to the
/// reply server. The parent shows the pick being said.
struct ConversationCrossOffView: View {
    var model: ConversationModel
    let cards: [ConversationCard]
    let picked: ConversationPick?

    /// The model's messages say "press Go"; the panel's button is Start.
    static func startWording(_ text: String) -> String {
        text.replacingOccurrences(of: "press Go", with: "press Start")
    }

    private var board: CardCrossOffBoard { model.board }
    private var state: CardCrossOff.State? { model.crossPickable ? model.cross : nil }
    private var pickedSlot: Int? { picked?.slot ?? board.pickedSlot }
    private var inputs: [BeatSymbol] { state?.inputs ?? board.inputs }
    private var running: Bool { pickedSlot == nil && state?.started == true }

    var body: some View {
        VStack(spacing: Theme.Space.stack) {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                rows(at: timeline.date)
            }
            if pickedSlot == nil {
                Text("Breathe on your beat · or tap a reply")
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                if !status.isEmpty {
                    Text(status)
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                controls
            }
        }
    }

    // MARK: Cards

    private func rows(at date: Date) -> some View {
        let time = date.timeIntervalSinceReferenceDate
        return VStack(spacing: Theme.Space.rowGap) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                row(card, index: index, time: time)
            }
        }
    }

    private func row(_ card: ConversationCard, index: Int, time: Double) -> some View {
        // 0 while in play, rising to 1 over 0.4 s once a beat (or the pick) crosses it off.
        let out = board.fade(card.slot, at: time)
        let isPicked = pickedSlot == card.slot
        let reading = running && state?.reading.contains(card.slot) == true
        let code: ReplyRow.Code = board.label(slot: card.slot)
            .map { .beats($0, inputs: inputs, open: running ? state?.beat : nil) } ?? .none
        return ReplyRow(index: index, card: card,
                        look: isPicked ? .picked : out > 0 ? .crossed(out) : reading ? .highlighted : .normal,
                        code: code, aiPending: false, enabled: pickedSlot == nil) {
            model.tap(card)
        }
    }

    private var status: String {
        guard let state else { return "" }
        if let warning = state.signalWarning { return warning }
        if !state.started {
            if state.settling { return "Band settling: press Start, or one big breath once it's done" }
            return "Waiting for the start: one big breath, or press Start"
        }
        if let left = model.crossRemaining {
            return String(format: "Beat %d of %d · %.0f s left", min((state.beat ?? 0) + 1, state.beatCount), state.beatCount, left)
        }
        return ""
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: Theme.Space.rowGap) {
            HStack(spacing: Theme.Space.s3) {
                Button("Start") { model.start() }
                    .buttonStyle(OutlineButtonStyle())
                    .disabled(state == nil || state?.started == true)
                    .accessibilityIdentifier("conv.start")
                Button { model.resetRound() } label: {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(OutlineButtonStyle())
                .disabled(state?.started != true)
                .accessibilityIdentifier("conv.reset")
            }
            if state?.started != true {
                startBar
            }
        }
    }

    /// How big the breath now is toward one that starts the round.
    private var startBar: some View {
        let depth = min(1, max(0, state?.startDepth ?? 0))
        return VStack(alignment: .leading, spacing: Theme.Space.s1) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.breathTint)
                    Capsule().fill(depth >= 1 ? Theme.signalGood : Theme.breath).frame(width: geo.size.width * depth)
                }
            }
            .frame(height: Theme.Size.progressBar)
            Text("or one big breath to start").themeType(.caption).foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Breath toward the start")
        .accessibilityValue("\(Int((depth * 100).rounded())) percent")
    }
}

/// The beats judged so far in a breath / hold round, for the right of the "Your replies" header: each judged beat as a
/// filled chip, the open beat as a "?" with a glow ring, beats still to come empty.
struct ReplyBeatChips: View {
    var model: ConversationModel

    var body: some View {
        let state = model.crossPickable ? model.cross : nil
        let inputs = state?.inputs ?? model.board.inputs
        let count = max(1, state?.beatCount ?? model.board.beatCount)
        let open = state?.started == true ? state?.beat : nil
        HStack(spacing: Theme.Space.s1) {
            ForEach(0..<count, id: \.self) { k in
                BeatChip(letter: k < inputs.count ? inputs[k].rawValue : k == open ? "?" : "",
                         filled: k < inputs.count)
                    .overlay {
                        if k == open {
                            RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                                .strokeBorder(Theme.glow, lineWidth: Theme.Stroke.heavy)
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Beats")
        .accessibilityValue(state.map { "beat \(min(($0.beat ?? 0) + 1, $0.beatCount)) of \($0.beatCount)" } ?? "")
    }
}

/// One reply card as a 64 pt DS PhraseCard row: the reply in Literata on the left, its code on the right (B/H beat chips,
/// or the dots and dashes). Highlighted is breath tint with a breath border, picked is glow, crossed off fades to 45%
/// with a dashed border and a strike.
struct ReplyRow: View {
    enum Look: Equatable {
        case normal, highlighted, picked
        /// How far the fade has gone, 0…1.
        case crossed(Double)
    }

    enum Code {
        /// The B/H label ("B·H"), the beats judged so far, and the open beat.
        case beats(String, inputs: [BeatSymbol], open: Int?)
        case morse(String)
        case none
    }

    let index: Int
    let card: ConversationCard
    let look: Look
    let code: Code
    /// AI cards may still replace this rule card.
    let aiPending: Bool
    let enabled: Bool
    let action: () -> Void

    private var crossed: Bool { if case .crossed = look { true } else { false } }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.phraseCard, style: .continuous)
        let fade: Double = if case .crossed(let out) = look { out } else { 0 }
        Button(action: action) {
            HStack(alignment: .center, spacing: Theme.Space.s3) {
                Text(card.text)
                    .themeType(.voiceMedium)
                    .strikethrough(crossed, color: Theme.textSecondary)
                    .foregroundStyle(crossed ? Theme.textSecondary : Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if card.source == "ai" {
                    Text("AI reply").themeType(.caption).foregroundStyle(Theme.textSecondary).fixedSize()
                } else if aiPending {
                    Text("quick reply").themeType(.caption).foregroundStyle(Theme.textSecondary).fixedSize()
                }
                codeView
                    .fixedSize()
                if look == .picked {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(Theme.Font.icon)
                        .foregroundStyle(Theme.glow)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Theme.Space.s4)
            .padding(.vertical, Theme.Space.s2)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.replyCard)
            .background(background, in: shape)
            .overlay { border(shape) }
            .opacity(1 - 0.55 * fade)
            .contentShape(shape)
        }
        .buttonStyle(ReplyPress(shape: shape))
        .allowsHitTesting(enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.text)
        .accessibilityValue(look == .picked ? "picked" : crossed ? "crossed" : "live")
        .accessibilityHint([card.source == "ai" ? "Suggested by AI." : nil, enabled ? "Double-tap to say it." : nil]
            .compactMap { $0 }.joined(separator: " "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("conv.reply.\(index)")
    }

    private var background: Color {
        switch look {
        case .highlighted: Theme.breathTint
        case .picked: Theme.glowTint
        case .normal, .crossed: Theme.surfaceRaised
        }
    }

    @ViewBuilder
    private func border(_ shape: RoundedRectangle) -> some View {
        switch look {
        case .highlighted: shape.strokeBorder(Theme.breath, lineWidth: Theme.Stroke.selected)
        case .picked: shape.strokeBorder(Theme.glow, lineWidth: Theme.Stroke.selected)
        case .crossed:
            shape.strokeBorder(Theme.lineStrong, style: StrokeStyle(lineWidth: Theme.Stroke.hairline, dash: [4, 4]))
        case .normal: shape.strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline)
        }
    }

    @ViewBuilder
    private var codeView: some View {
        switch code {
        case .beats(let label, let inputs, let open):
            HStack(spacing: Theme.Space.s1) {
                ForEach(Array(label.split(separator: "·").enumerated()), id: \.offset) { k, letter in
                    let letter = String(letter)
                    let filled = k < inputs.count && inputs[k].rawValue == letter
                    let struck = k < inputs.count && inputs[k].rawValue != letter
                    Group {
                        if letter == "C" {
                            clenchChip(filled: filled, struck: struck)
                        } else {
                            BeatChip(letter: letter, filled: filled, struck: struck)
                        }
                    }
                    .overlay {
                        if k == open {
                            RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                                .strokeBorder(Theme.glow, lineWidth: Theme.Stroke.heavy)
                        }
                    }
                }
            }
        case .morse(let code):
            MorseCode(code, size: .m)
        case .none:
            EmptyView()
        }
    }

    /// The clench chip, at BeatChip's size: a breath-tint square with the letter.
    private func clenchChip(filled: Bool, struck: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        return Text("C")
            .font(Theme.Font.chip)
            .foregroundStyle(Theme.breath)
            .opacity(struck ? 0.3 : 1)
            .padding(.horizontal, Theme.Space.s1)
            .frame(minWidth: Theme.Size.chip, minHeight: Theme.Size.chip)
            .background(Theme.breathTint, in: shape)
            .overlay(shape.strokeBorder(Theme.breath, lineWidth: filled && !struck ? Theme.Stroke.selected : Theme.Stroke.hairline))
            .overlay {
                if struck {
                    GeometryReader { proxy in
                        Path { path in
                            path.move(to: CGPoint(x: 4, y: proxy.size.height - 4))
                            path.addLine(to: CGPoint(x: proxy.size.width - 4, y: 4))
                        }
                        .stroke(Theme.textSecondary, style: StrokeStyle(lineWidth: Theme.Stroke.selected, lineCap: .round))
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("C")
    }
}

/// A plain button whose pressed state shades the reply card's shape (the card draws its own border and look).
private struct ReplyPress: ButtonStyle {
    let shape: RoundedRectangle

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(configuration.isPressed ? Theme.breath.opacity(0.18) : .clear, in: shape)
    }
}
