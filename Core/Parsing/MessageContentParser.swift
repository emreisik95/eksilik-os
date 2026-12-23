import Foundation
import Kanna

struct MessageContentParser {
    static func parse(
        html: String,
        currentUsername: String? = nil,
        participant: String? = nil
    ) -> [Message] {
        guard let doc = HTMLParser.parse(html) else { return [] }
        return articleElements(in: doc).enumerated().map { index, article in
            parseArticle(
                article,
                index: index,
                currentUsername: currentUsername,
                participant: participant
            )
        }
    }

    /// The thread id to request earlier messages with, when the conversation
    /// page holds only its newest messages.
    static func olderMessagesThreadID(html: String) -> String? {
        normalized(HTMLParser.parse(html)?.at_css("#msg-load-older")?["data-thread-id"]).nilIfEmpty
    }

    static func participantAvatarURL(html: String) -> String? {
        ImageURLNormalizer.avatar(HTMLParser.parse(html)?.at_css(".msg-thread-avatar")?["src"])
    }

    /// A batch of earlier messages, which the server renders as bare rows. Nil
    /// when the response is not such a batch.
    static func parseOlderMessages(
        html: String,
        currentUsername: String?,
        participant: String?
    ) -> (messages: [Message], hasMore: Bool)? {
        guard let doc = HTMLParser.parse(html), let meta = doc.at_css(".msg-older-meta") else { return nil }
        let messages = doc.css(".msg-row").enumerated().map { index, row in
            parseArticle(row, index: index, currentUsername: currentUsername, participant: participant)
        }
        return (messages, meta["data-has-more"]?.lowercased() == "true")
    }

    /// Whether the page is a conversation without messages, as opposed to a
    /// page whose markup this parser does not know.
    static func isEmptyConversation(html: String) -> Bool {
        guard let doc = HTMLParser.parse(html), doc.at_css(".msg-row") == nil else { return false }
        return doc.at_css("#msg-thread-body, #message-thread, ul[id^=message-thread], .message-thread") != nil
    }

    private static func articleElements(in document: Kanna.HTMLDocument) -> [Kanna.XMLElement] {
        let rows = Array(document.css("#msg-thread-body .msg-row"))
        if !rows.isEmpty { return rows }

        let current = Array(document.css("#message-thread article"))
        if !current.isEmpty { return current }

        let legacy = Array(document.css("ul[id^=message-thread] li article"))
        if !legacy.isEmpty { return legacy }
        return Array(document.css(".message-thread article"))
    }

    private static func parseArticle(
        _ article: Kanna.XMLElement,
        index: Int,
        currentUsername: String?,
        participant: String?
    ) -> Message {
        let paragraph = article.at_css(".msg-bubble-text") ?? article.at_css("p")
        let content = paragraph?.toHTML
            ?? paragraph?.text
            ?? article.at_css(".message-content")?.text
            ?? ""
        let direction = messageDirection(for: article)
        let sender = messageSender(
            for: article,
            direction: direction,
            currentUsername: currentUsername,
            participant: participant
        )
        let serverID = article["data-message-id"]
            ?? article["data-id"]
            ?? article["id"]
            ?? article.at_css(".message-report-link")?["data-id"]

        return Message(
            id: normalized(serverID).nilIfEmpty ?? "message-\(index)",
            contentHTML: content,
            contentText: HTMLPlainText.render(content),
            sender: sender,
            date: messageDate(for: article),
            direction: direction
        )
    }

    /// Message rows show only the time and leave the day to separators between
    /// them, so the day comes from the machine-readable timestamp.
    private static func messageDate(for article: Kanna.XMLElement) -> String {
        guard let time = article.at_css("time") else { return "" }
        let shown = normalized(time.text)
        guard article.className?.split(separator: " ").contains("msg-row") == true,
              let day = time["datetime"]?.split(separator: "T").first?.split(separator: "-"),
              day.count == 3 else { return shown }
        return "\(day[2]).\(day[1]).\(day[0]) \(shown)"
    }

    private static func messageDirection(for article: Kanna.XMLElement) -> MessageDirection {
        let classNames = article.className?.lowercased().split(separator: " ") ?? []
        if classNames.contains("incoming") || classNames.contains("from-them") { return .incoming }
        if classNames.contains("outgoing") || classNames.contains("from-me") { return .outgoing }
        return .unknown
    }

    private static func messageSender(
        for article: Kanna.XMLElement,
        direction: MessageDirection,
        currentUsername: String?,
        participant: String?
    ) -> String {
        let explicit = normalized(
            article.at_css(".sender")?.text
                ?? article.at_css("h3 a")?.text
                ?? article.at_css("h3")?.text
        )
        if !explicit.isEmpty { return explicit }

        switch direction {
        case .incoming: return participant ?? ""
        case .outgoing: return currentUsername ?? ""
        case .unknown: return ""
        }
    }

    private static func normalized(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
