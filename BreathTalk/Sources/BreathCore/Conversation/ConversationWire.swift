import Foundation

/// One reply card in the Conversation tab: its slot (1–4), its breath code (the reply server's slot codes, `..` `.-`
/// `-.` `--`, then a short breath to confirm), and where it came from (`rules` or `ai`).
public struct ConversationCard: Codable, Sendable, Equatable, Identifiable {
    public let slot: Int
    public let code: String
    public let text: String
    public let source: String
    public var id: Int { slot }

    public init(slot: Int, code: String, text: String, source: String) {
        self.slot = slot
        self.code = code
        self.text = text
        self.source = source
    }
}

/// The card the user picked, and how: `breath` (through `breathtalk live` and `/symbol`) or `tap`.
public struct ConversationPick: Codable, Sendable, Equatable {
    public let slot: Int
    public let code: String
    public let text: String
    public let source: String
    public let via: String

    public init(slot: Int, code: String, text: String, source: String, via: String) {
        self.slot = slot
        self.code = code
        self.text = text
        self.source = source
        self.via = via
    }

    /// `card`, picked `via` breath or tap.
    public init(_ card: ConversationCard, via: String) {
        self.init(slot: card.slot, code: card.code, text: card.text, source: card.source, via: via)
    }
}

/// The reply server's answer to `POST /hear`, `GET /conversation` and `POST /pick` (breathcode/conversation_server.py).
public struct ConversationExchange: Codable, Sendable, Equatable {
    public let exchangeID: String?
    /// The server's menu for these cards; nil when another menu (a Word Waves round) was open, so only taps pick.
    public let menuID: String?
    public let transcript: String?
    public let heard: Bool?
    public let input: String?
    public let source: String?
    /// AI cards may still replace these (only while nobody has breathed on them).
    public let aiPending: Bool?
    /// Breathing a code can pick a card right now.
    public let breathPick: Bool?
    public let phase: String?
    public let pattern: String?
    public let candidate: String?
    public let picked: ConversationPick?
    public let error: String?
    public let cards: [ConversationCard]?
    public let notice: String?

    enum CodingKeys: String, CodingKey {
        case exchangeID = "exchange_id", menuID = "menu_id", aiPending = "ai_pending", breathPick = "breath_pick"
        case transcript, heard, input, source, phase, pattern, candidate, picked, error, cards, notice
    }

    public init(exchangeID: String?, menuID: String?, transcript: String? = nil, heard: Bool? = nil, input: String? = nil,
                source: String? = nil, aiPending: Bool? = nil, breathPick: Bool? = nil, phase: String? = nil,
                pattern: String? = nil, candidate: String? = nil, picked: ConversationPick? = nil, error: String? = nil,
                cards: [ConversationCard]? = nil, notice: String? = nil) {
        self.exchangeID = exchangeID
        self.menuID = menuID
        self.transcript = transcript
        self.heard = heard
        self.input = input
        self.source = source
        self.aiPending = aiPending
        self.breathPick = breathPick
        self.phase = phase
        self.pattern = pattern
        self.candidate = candidate
        self.picked = picked
        self.error = error
        self.cards = cards
        self.notice = notice
    }

    /// The cards as the reply server's menu state, to arm a `ContextSession` (only a previewed card can be said).
    public var menuState: ReplyState? {
        guard let menuID, let cards, !cards.isEmpty else { return nil }
        return ReplyState(event: "state", phase: phase ?? "ready", menu_id: menuID, pattern: pattern ?? "",
                          candidate: candidate, responses: cards.map { ReplyState.Card(code: $0.code, text: $0.text) },
                          transcript: transcript)
    }

    /// `..` → `• •`, `.-` → `• —`: a code as the breaths to take.
    public static func codeGlyphs(_ code: String) -> String {
        code.map { $0 == "." ? "•" : $0 == "-" ? "—" : String($0) }.joined(separator: " ")
    }
}
