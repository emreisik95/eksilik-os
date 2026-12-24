import Foundation
import Kanna

enum ProfileExtrasParser {
    /// `nil` when the page is neither a list this knows nor the site's own
    /// "nothing here" note, so a changed page is not shown as an empty one.
    static func parse(html: String, kind: ProfileExtraKind) -> [ProfileExtraItem]? {
        guard let doc = HTMLParser.parse(html) else { return nil }
        let items: [ProfileExtraItem]
        switch kind {
        case .favoriteAuthors: items = authors(in: doc)
        case .channels: items = channels(in: doc)
        case .references: items = references(in: doc)
        case .requests: items = topics(in: doc)
        }
        if !items.isEmpty { return items }

        let isKnownEmptyPage = doc.at_css("table.schedule-table, div.reference-list, div.user-info-container") != nil
            || (doc.text ?? "").contains("yok ki öyle")
        return isKnownEmptyPage ? [] : nil
    }

    static func parseTopicCreator(html: String) -> TopicCreator? {
        guard let doc = HTMLParser.parse(html) else { return nil }
        let root = doc.at_css("#title-info")
        let links = root.map { Array($0.css("a[href]")) } ?? Array(doc.css("a[href]"))
        if let nick = links.lazy.compactMap(authorNick).first {
            return .author(nick)
        }
        let note = clean(root?.at_css("span")?.text ?? root?.text ?? doc.text)
        return note.isEmpty ? nil : .note(note)
    }

    static func parseRelatedAuthors(json: Data) throws -> [RelatedAuthor] {
        return try JSONDecoder().decode(RelatedAuthorsPage.self, from: json).relations.items.map {
            RelatedAuthor(
                id: String($0.authorID),
                nick: $0.nick.value,
                avatarURL: ImageURLNormalizer.avatar($0.picture)
            )
        }
    }

    private static func authors(in doc: HTMLDocument) -> [ProfileExtraItem] {
        numbered(doc.css("table.schedule-table tbody td > a[href]").compactMap { link in
            authorNick(link).map { ProfileExtraRow(title: $0, target: .author($0)) }
        })
    }

    private static func channels(in doc: HTMLDocument) -> [ProfileExtraItem] {
        numbered(doc.css("table.schedule-table tbody tr").compactMap { row in
            guard let link = row.at_css("a.index-link[href]"),
                  let href = link["href"], href.hasPrefix("/basliklar/") else { return nil }
            let title = clean(link.text)
            guard !title.isEmpty else { return nil }
            let count = row.css("span[title]").compactMap { $0["title"] }.first { $0.contains("entry") }
            return ProfileExtraRow(title: title, detail: count, target: .topicList(link: href))
        })
    }

    private static func references(in doc: HTMLDocument) -> [ProfileExtraItem] {
        numbered(doc.css("table.striped tbody div.user").compactMap { user in
            let row = user.parent
            let info = clean(row?.at_css("span.info-text")?.text)
            let nick = user.css("a[href]").lazy.compactMap(authorNick).first
                ?? clean(user.text).replacingOccurrences(of: info, with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !nick.isEmpty else { return nil }
            return ProfileExtraRow(title: nick, detail: info.isEmpty ? nil : info, target: .author(nick))
        })
    }

    private static func topics(in doc: HTMLDocument) -> [ProfileExtraItem] {
        // The page also carries the site's own topic index beside the list.
        let sidebar = Set(doc.css("#partial-index a[href], #index-section a[href]").compactMap { $0["href"] })
        return numbered(doc.css("a[href]").compactMap { link in
            guard let href = link["href"], href.hasPrefix("/"), !sidebar.contains(href),
                  TopicRequest(link: href).path.range(of: #"--\d+$"#, options: .regularExpression) != nil else {
                return nil
            }
            let count = clean(link.at_css("small")?.text)
            var title = clean(link.text)
            if !count.isEmpty, title.hasSuffix(count) { title = clean(String(title.dropLast(count.count))) }
            guard !title.isEmpty else { return nil }
            return ProfileExtraRow(title: title, detail: count.isEmpty ? nil : count, target: .topic(link: href))
        })
    }

    private static func authorNick(_ link: Kanna.XMLElement) -> String? {
        guard let href = link["href"], href.hasPrefix("/biri/"), href.count > "/biri/".count else { return nil }
        let text = clean(link.text)
        if !text.isEmpty { return text.hasPrefix("@") ? String(text.dropFirst()) : text }
        return TopicRequest(link: href).path.components(separatedBy: "/").last
    }

    private static func numbered(
        _ rows: [ProfileExtraRow]
    ) -> [ProfileExtraItem] {
        rows.enumerated().map { ProfileExtraItem(id: $0, title: $1.title, detail: $1.detail, target: $1.target) }
    }

    private static func clean(_ text: String?) -> String {
        (text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

private struct ProfileExtraRow {
    let title: String
    var detail: String?
    let target: ProfileExtraItem.Target
}

private struct RelatedAuthorsPage: Decodable {
    let relations: RelatedAuthorItems

    enum CodingKeys: String, CodingKey {
        case relations = "Relations"
    }
}

private struct RelatedAuthorItems: Decodable {
    let items: [RelatedAuthorItem]

    enum CodingKeys: String, CodingKey {
        case items = "Items"
    }
}

private struct RelatedAuthorItem: Decodable {
    let authorID: Int
    let nick: RelatedAuthorNick
    let picture: String?

    enum CodingKeys: String, CodingKey {
        case authorID = "Id"
        case nick = "Nick"
        case picture = "Picture"
    }
}

private struct RelatedAuthorNick: Decodable {
    let value: String

    enum CodingKeys: String, CodingKey {
        case value = "Value"
    }
}
