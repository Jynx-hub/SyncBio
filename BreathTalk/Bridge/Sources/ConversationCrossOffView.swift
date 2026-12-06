import SwiftUI
import BreathCore

/// The Conversation tab's breath / hold panel, in the Game tab's cross-off look: each reply card with its code of beats,
/// a strip with one cell per beat that pulses through the open beat, a big Start button, Reset, and the final pick.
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
        VStack(spacing: 10) {
            header
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                VStack(spacing: 10) {
                    rows(at: timeline.date)
                    beatStrip
                }
            }
            if pickedSlot == nil, !status.isEmpty {
                Text(status)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            controls
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(LinearGradient(colors: [Color(red: 0.17, green: 0.21, blue: 0.34), Color(red: 0.09, green: 0.11, blue: 0.20)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Header

    private var header: some View {
        let clench = board.assignments.contains { $0.label.split(separator: "·").contains("C") }
        return Text(clench ? "Each beat: breathe (B), hold (H) or clench (C)" : "Each beat: breathe (B) or hold (H)")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Cards

    private func rows(at date: Date) -> some View {
        let time = date.timeIntervalSinceReferenceDate
        return VStack(spacing: 8) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
                row(i, card, time: time)
            }
        }
    }

    private func row(_ i: Int, _ card: ConversationCard, time: Double) -> some View {
        // 0 while in play, rising to 1 over 0.4 s once a beat (or the pick) crosses it off.
        let out = board.fade(card.slot, at: time)
        let color = GameView.palette[i % GameView.palette.count]
        let isPicked = pickedSlot == card.slot
        let reading = running && state?.reading.contains(card.slot) == true
        let label = board.label(slot: card.slot)
        return Button { model.tap(card) } label: {
            HStack(spacing: 10) {
                Text(card.text)
                    .font(.system(size: 20, weight: reading || isPicked ? .heavy : .semibold))
                    .strikethrough(out > 0, color: .white.opacity(0.7))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.leading)
                if reading {
                    Text("reading…").font(.caption.weight(.bold)).foregroundStyle(GameView.litTint)
                }
                Spacer(minLength: 4)
                if card.source == "ai" {
                    Text("AI").font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.purple.opacity(0.35), in: Capsule())
                        .foregroundStyle(.white)
                }
                if isPicked {
                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(.green)
                }
                if let label {
                    chips(label, color: color)
                } else {
                    Text("tap").font(.caption.weight(.bold)).padding(.horizontal, 6).padding(.vertical, 2)
                        .overlay(Capsule().stroke(color.opacity(0.6), lineWidth: 1))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isPicked ? Color.green.opacity(0.3) : reading ? GameView.litTint.opacity(0.28) : color.opacity(0.12 * (1 - out)))
            )
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.green.opacity(isPicked ? 0.8 : 0), lineWidth: 2))
            .foregroundStyle(isPicked ? Color.white : color.opacity(1 - 0.75 * out))
            .opacity(1 - 0.45 * out)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Tap to pick until something is picked; the row keeps its look either way.
        .allowsHitTesting(pickedSlot == nil)
        .accessibilityHint(pickedSlot == nil ? "Says this reply" : "")
    }

    /// A card's code: any letter, from the code text. B is a filled circle, H an outline, C a rounded square; judged
    /// beats dim and the open beat is ringed.
    private func chips(_ label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(label.split(separator: "·").enumerated()), id: \.offset) { k, letter in
                chip(String(letter), done: k < inputs.count, current: running && k == state?.beat, color: color)
            }
        }
    }

    @ViewBuilder
    private func chip(_ letter: String, done: Bool, current: Bool, color: Color) -> some View {
        let filled = letter != "H"
        let text = Text(letter)
            .font(.system(size: 14, weight: .heavy, design: .rounded))
            .frame(width: 26, height: 26)
        let ink = filled ? Color.black.opacity(done ? 0.5 : 0.85) : color.opacity(done ? 0.4 : 1)
        if letter == "C" {
            text
                .background(RoundedRectangle(cornerRadius: 6).fill(color.opacity(done ? 0.35 : 0.85)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(color.opacity(done ? 0.35 : 0.9), lineWidth: current ? 3 : 1.5))
                .foregroundStyle(ink)
        } else {
            text
                .background(Circle().fill(letter == "B" ? color.opacity(done ? 0.35 : 0.85) : .clear))
                .overlay(Circle().stroke(color.opacity(done ? 0.35 : 0.9), lineWidth: current ? 3 : 1.5))
                .foregroundStyle(letter == "B" ? ink : color.opacity(done ? 0.4 : 1))
        }
    }

    // MARK: Beats

    /// One cell per beat, as in the Game: judged beats show what they read, the open one pulses (and says "holding"
    /// while a breath that began in it may be forming), and a beat a breath is being read for glows.
    private var beatStrip: some View {
        HStack(spacing: 8) {
            ForEach(0..<beatCount, id: \.self) { k in
                beatCell(k)
            }
        }
        .frame(height: 64)
    }

    private func beatCell(_ k: Int) -> some View {
        let judged = k < inputs.count ? inputs[k] : nil
        let open = running && k == state?.beat
        let reading = running && k == state?.readingBeat
        let fraction = open ? state?.beatFraction ?? 0 : 0
        return ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(reading ? GameView.litTint.opacity(0.3) : .white.opacity(open ? 0.12 : 0.05))
            if open {
                Circle()
                    .fill(Color.orange.opacity(0.25 + 0.35 * (1 - fraction)))
                    .scaleEffect(0.35 + 0.6 * fraction)
                    .padding(6)
            }
            VStack(spacing: 2) {
                Text(judged.map(\.rawValue) ?? (reading ? "…" : open ? "now" : "\(k + 1)"))
                    .font(.headline.weight(.heavy))
                Text(judged.map(GameModel.beatName) ?? (reading ? "reading…" : open && state?.holding == true ? "holding" : open ? "beat \(k + 1)" : ""))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .overlay(alignment: .bottomLeading) {
            GeometryReader { geo in
                Capsule().fill(Color.orange.opacity(0.85))
                    .frame(width: geo.size.width * fraction, height: 4)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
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
            pickBanner(slot)
        } else if state?.started == true {
            Button { model.resetRound() } label: {
                Label("Reset", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .font(.footnote.weight(.semibold))
        } else {
            VStack(spacing: 6) {
                Button { model.start() } label: {
                    Text("Start").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(state == nil)
                startBar
            }
        }
    }

    /// How big the breath now is toward one that starts the round.
    private var startBar: some View {
        let depth = min(1, max(0, state?.startDepth ?? 0))
        return VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1))
                    Capsule().fill(depth >= 1 ? Color.green : Color.orange).frame(width: geo.size.width * depth)
                }
            }
            .frame(height: 4)
            Text("or one big breath to start").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func pickBanner(_ slot: Int) -> some View {
        let text = picked?.text ?? cards.first { $0.slot == slot }?.text ?? ""
        let code = board.label(slot: slot).map { " (\($0))" } ?? ""
        let said = picked != nil
        return HStack(spacing: 10) {
            Image(systemName: said ? "speaker.wave.2.fill" : "ellipsis.bubble.fill")
            Text(said ? "Said “\(text)”" : "Picked “\(text)”\(code), saying it…")
                .font(.headline)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.green.opacity(0.35)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.green.opacity(0.8), lineWidth: 1.5))
    }
}
