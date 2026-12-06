import SwiftUI
import BreathCore

/// The Conversation tab's breath / hold panel, in the end-state reply look: each reply card with its code of beats,
/// a strip with one cell per beat that pulses through the open beat, a Start pill, Reset, and the pick being said.
/// Cards whose code no longer matches are struck through and fade. Tapping a card is the fallback pick; every pick goes
/// through the model's `choose`, which sends `/pick` to the reply server.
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
    private var beatCount: Int { max(1, state?.beatCount ?? board.beatCount) }
    private var running: Bool { pickedSlot == nil && state?.started == true }

    var body: some View {
        VStack(spacing: Theme.Space.stack) {
            header
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                VStack(spacing: Theme.Space.stack) {
                    rows(at: timeline.date)
                    beatStrip
                }
            }
            if pickedSlot == nil, !status.isEmpty {
                Text(status)
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            controls
        }
    }

    // MARK: Header

    private var header: some View {
        let clench = board.assignments.contains { $0.label.split(separator: "·").contains("C") }
        return Text(clench ? "Each beat: breathe (B), hold (H) or clench (C)" : "Each beat: breathe (B) or hold (H)")
            .themeType(.subheadStrong)
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Cards

    private func rows(at date: Date) -> some View {
        let time = date.timeIntervalSinceReferenceDate
        return VStack(spacing: Theme.Space.rowGap) {
            ForEach(cards) { card in
                row(card, time: time)
            }
        }
    }

    private func row(_ card: ConversationCard, time: Double) -> some View {
        // 0 while in play, rising to 1 over 0.4 s once a beat (or the pick) crosses it off.
        let out = board.fade(card.slot, at: time)
        let isPicked = pickedSlot == card.slot
        let reading = running && state?.reading.contains(card.slot) == true
        let label = board.label(slot: card.slot)
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.replyCard, style: .continuous)
        let highlighted = isPicked || reading
        return Button { model.tap(card) } label: {
            HStack(alignment: .center, spacing: 12) {
                Group {
                    if let label {
                        chips(label)
                    } else {
                        Text("tap").themeType(.caption).foregroundStyle(Theme.textTertiary)
                    }
                }
                .fixedSize()
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.text)
                        .themeType(.headline)
                        .strikethrough(out > 0, color: Theme.textTertiary)
                        .foregroundStyle(out > 0 ? Theme.textTertiary : Theme.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if reading {
                        Text("reading…").themeType(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                if card.source == "ai" {
                    TextTag("AI")
                }
                if isPicked {
                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(Theme.dot)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.replyCard)
            .background(highlighted ? Theme.accentSoft : Theme.card, in: shape)
            .overlay(shape.strokeBorder(isPicked ? Theme.dot : reading ? Theme.accent : Theme.strokeSubtle,
                                        lineWidth: highlighted ? Theme.Stroke.selected : Theme.Stroke.hairline))
            .opacity(1 - 0.5 * out)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        // Tap to pick until something is picked; the row keeps its look either way.
        .allowsHitTesting(pickedSlot == nil)
        .accessibilityHint(pickedSlot == nil ? "Says this reply" : "")
    }

    /// A card's code: any letter, from the code text. B is a purple dot, H a magenta dash, C a navy square; a judged
    /// beat that matched gets an accent ring, the one that ruled the card out is struck, and the open beat is ringed.
    private func chips(_ label: String) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(label.split(separator: "·").enumerated()), id: \.offset) { k, letter in
                let letter = String(letter)
                let filled = k < inputs.count && inputs[k].rawValue == letter
                let struck = k < inputs.count && inputs[k].rawValue != letter
                Group {
                    if letter == "C" {
                        clenchChip(filled: filled, struck: struck)
                    } else {
                        BeatChip(letter: letter, filled: filled, struck: struck, compact: true)
                    }
                }
                .overlay {
                    if running && k == state?.beat {
                        RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                            .strokeBorder(Theme.accent, lineWidth: Theme.Stroke.heavy)
                    }
                }
            }
        }
    }

    /// The clench chip, at BeatChip's compact size: a soft navy square with the letter.
    private func clenchChip(filled: Bool, struck: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        return Text("C")
            .font(Theme.Font.chipCompact)
            .foregroundStyle(Theme.onAccent)
            .opacity(struck ? 0.3 : 1)
            .padding(.horizontal, 4)
            .frame(minWidth: Theme.Size.chipCompact, minHeight: Theme.Size.chipCompact)
            .background(Theme.accentSoft, in: shape)
            .overlay(shape.strokeBorder(Theme.accent, lineWidth: filled && !struck ? Theme.Stroke.selected : Theme.Stroke.hairline))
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
            .accessibilityLabel("C")
    }

    // MARK: Beats

    /// One cell per beat, as in the Game: judged beats show what they read, the open one pulses (and says "holding"
    /// while a breath that began in it may be forming), and a beat a breath is being read for glows.
    private var beatStrip: some View {
        HStack(spacing: Theme.Space.stripGap) {
            ForEach(0..<beatCount, id: \.self) { k in
                beatCell(k)
            }
        }
    }

    private func beatCell(_ k: Int) -> some View {
        let open = running && k == state?.beat
        let reading = running && k == state?.readingBeat
        if k < inputs.count {
            let judged = inputs[k]
            return BeatCell(big: judged.rawValue, small: GameModel.beatName(judged), state: .judged)
        }
        if reading {
            return BeatCell(big: "…", small: "reading…", state: .reading)
        }
        if open {
            return BeatCell(big: "now", small: state?.holding == true ? "holding" : "beat \(k + 1)", state: .open,
                            fraction: state?.beatFraction ?? 0)
        }
        return BeatCell(big: "\(k + 1)", small: "", state: .future)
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

    @ViewBuilder
    private var controls: some View {
        if let slot = pickedSlot {
            // Once said, the parent shows the "You said" card.
            if picked == nil {
                pickBanner(slot)
            }
        } else if state?.started == true {
            Button { model.resetRound() } label: {
                Label("Reset", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(OutlineButtonStyle())
        } else {
            VStack(spacing: Theme.Space.rowGap) {
                Button("Start") { model.start() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(state == nil)
                startBar
            }
        }
    }

    /// How big the breath now is toward one that starts the round.
    private var startBar: some View {
        let depth = min(1, max(0, state?.startDepth ?? 0))
        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.accentSoft)
                    Capsule().fill(depth >= 1 ? Theme.good : Theme.accent).frame(width: geo.size.width * depth)
                }
            }
            .frame(height: Theme.Size.progressBar)
            Text("or one big breath to start").themeType(.caption).foregroundStyle(Theme.textTertiary)
        }
    }

    private func pickBanner(_ slot: Int) -> some View {
        let text = cards.first { $0.slot == slot }?.text ?? ""
        let code = board.label(slot: slot).map { " (\($0))" } ?? ""
        return HStack(spacing: 10) {
            Image(systemName: "ellipsis.bubble.fill").foregroundStyle(Theme.dot)
            Text("Picked “\(text)”\(code), saying it…")
                .themeType(.headline)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .highlightCard()
    }
}
