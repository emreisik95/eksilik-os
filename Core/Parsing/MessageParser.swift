import Foundation
import Kanna

struct MessageParser {
    static func parseThreadList(html: String) -> [MessageThread] {
        guard let doc = HTMLParser.parse(html) else { return [] }
        let listItems = Array(doc.css("#msg-pinned-threads .msg-list-item, #msg-threads .msg-list-item"))
        if !listItems.isEmpty {
            var seen = Set<String>()
            return listItems.compactMap(parseListItem).filter { seen.insert($0.id).inserted }
        }

        let legacyRows = Array(doc.css("ul[id^=threads] li"))
        if !legacyRows.isEmpty {
            return legacyRows.compactMap(parseThread)
        }

        let currentRows = Array(doc.css(".message-thread-list .thread"))
        return currentRows.compactMap(parseThread)
    }

    /// Whether the page is an inbox without conversations, as opposed to a page
    /// whose markup this parser does not know.
    static func isEmptyInbox(html: String) -> Bool {
        guard let doc = HTMLParser.parse(html), doc.at_css(".msg-list-item") == nil else { return false }
        return doc.at_css(".msg-list-page, #msg-threads, ul[id^=threads], .message-thread-list") != nil
    }

    static func threadIdentifier(from href: String) -> String? {
        guard let components = URLComponents(string: href) else { return nil }

        if let scheme = components.scheme?.lowercased() {
            guard scheme == "https" || scheme == "http",
                  let host = components.host?.lowercased(),
                  host == "eksisozluk.com" || host == "www.eksisozluk.com" else {
                return nil
            }
        } else if let host = components.host?.lowercased(),
                  host != "eksisozluk.com" && host != "www.eksisozluk.com" {
            return nil
        }

        let pathParts = components.percentEncodedPath
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        guard pathParts.count == 2, pathParts[0].lowercased() == "mesaj" else {
            return nil
        }

        let identifier = (pathParts[1].removingPercentEncoding ?? pathParts[1])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return identifier.isEmpty ? nil : identifier
    }

    private static func parseListItem(row: Kanna.XMLElement) -> MessageThread? {
        let href = row.at_css("a.msg-list-thread-link")?["href"] ?? row["data-thread-url"]
        let username = normalizedText(row.at_css(".msg-list-nick")?.text ?? row["data-nick"])
        guard let href, let identifier = threadIdentifier(from: href), !username.isEmpty else { return nil }

        let unreadCount = row["data-unread-count"].flatMap(Int.init) ?? 0
        let classNames = row.className?.split(separator: " ") ?? []
        return MessageThread(
            id: identifier,
            username: username,
            preview: normalizedText(row.at_css(".msg-list-preview")?.text ?? row["data-summary"]),
            date: normalizedText(row.at_css("time")?.text),
            messageCount: "",
            link: identifier,
            isUnread: unreadCount > 0 || classNames.contains("is-unread"),
            avatarURL: ImageURLNormalizer.avatar(row.at_css(".msg-list-avatar")?["src"])
        )
    }

    private static func parseThread(row: Kanna.XMLElement) -> MessageThread? {
        guard let linkElement = row.at_css("a[href*='/mesaj/']"),
              let href = linkElement["href"],
              let identifier = threadIdentifier(from: href) else {
            return nil
        }

        let count = normalizedText(
            row.at_css("h2 small")?.text
                ?? row.at_css(".message-count")?.text
                ?? row["data-message-count"]
        )
        var username = normalizedText(
            row.at_css(".username")?.text
                ?? row["data-username"]
                ?? row.at_css("h2")?.text
        )
        if !count.isEmpty, username.hasSuffix(count) {
            username = normalizedText(String(username.dropLast(count.count)))
        }
        guard !username.isEmpty else { return nil }

        let preview = normalizedText(
            row.at_css(".preview")?.text
                ?? linkElement.at_css("p")?.text
                ?? row.at_css("p")?.text
        )
        let date = normalizedText(row.at_css("time")?.text)
        let classNames = [row.className, row.at_css("article")?.className]
            .compactMap { $0?.lowercased() }
            .joined(separator: " ")
        let unreadAttribute = row["data-unread"]?.lowercased()
        let isUnread = classNames.split(separator: " ").contains("unread")
            || unreadAttribute == "true"
            || unreadAttribute == "1"

        return MessageThread(
            id: identifier,
            username: username,
            preview: preview,
            date: date,
            messageCount: count,
            link: identifier,
            isUnread: isUnread,
            avatarURL: ImageURLNormalizer.avatar(row.at_css("img[class*=avatar]")?["src"])
        )
    }

    private static func normalizedText(_ value: String?) -> String {
        (value ?? "")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
