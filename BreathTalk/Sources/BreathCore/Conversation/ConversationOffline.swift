import Foundation

extension ConversationExchange {
    /// The reply server's slot codes (breathcode/breath_language.py `CODES`), in card order.
    public static let slotCodes = ["..", ".-", "-.", "--"]

    /// Cards for when the phone can't reach the reply server at all: the same rules as
    /// `breathcode/offline_replies.py` (offered options first, Yes/No for a yes/no question, at most four). There is no
    /// server menu, so they can only be tapped. A nil question (audio that never reached the Mac) asks to repeat.
    public static func offline(question: String?, error: String) -> ConversationExchange {
        let texts = offlineReplies(question)
        let cards = texts.enumerated().map {
            ConversationCard(slot: $0.offset + 1, code: slotCodes[$0.offset], text: $0.element, source: "rules")
        }
        let heard = HeardQuestion(transcript: question, at: Date())
        return ConversationExchange(exchangeID: nil, menuID: nil, transcript: heard?.text, heard: heard != nil,
                                    input: question == nil ? "audio" : "text", source: "rules", aiPending: false,
                                    breathPick: false, phase: "inactive", error: error, cards: cards)
    }

    static func offlineReplies(_ question: String?) -> [String] {
        guard let heard = HeardQuestion(transcript: question, at: Date()) else {
            return ["Please repeat.", "I need water.", "I need assistance.", "I want to explain."]
        }
        if !heard.alternatives.isEmpty {
            var cards = heard.alternatives.prefix(3).map { $0.prefix(1).uppercased() + $0.dropFirst() + ", please." }
            for extra in ["Neither, thank you.", "Something else."] where cards.count < 4 { cards.append(extra) }
            return cards
        }
        let q = HeardQuestion.clean(heard.text)
        if q.contains("how are you") || q.contains("how do you feel") {
            return ["I feel good.", "I am uncomfortable.", "I am tired.", "I want to explain."]
        }
        if heard.isYesNo { return ["Yes.", "No.", "I am not sure.", "Please repeat."] }
        let first = q.split(separator: " ").first.map(String.init) ?? ""
        if ["what", "anything"].contains(first), ["need", "want", "like"].contains(where: { q.contains($0) }) {
            return ["I need water.", "I am in pain.", "I need the bathroom.", "Something else."]
        }
        return ["I need water.", "I need assistance.", "Please repeat.", "I want to explain."]
    }
}
