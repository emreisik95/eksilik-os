import Foundation
import Kanna

struct EntryPageParser {
    struct ParsedPage {
        let title: String
        let slug: String
        let topicId: String
        let entries: [Entry]
        let pagination: Pagination
        let showAllLinks: [(text: String, link: String)]
        let isTracked: Bool
    }

    static func parse(html: String, currentUsername: String?) -> ParsedPage {
        guard let doc = HTMLParser.parse(html) else {
            return ParsedPage(title: "", slug: "", topicId: "", entries: [], pagination: .empty, showAllLinks: [], isTracked: false)
        }

        // Parse topic title
        var title = ""
        var slug = ""
        var topicId = ""
        if let titleEl = doc.at_css("h1[id^=title]") {
            title = titleEl["data-title"] ?? titleEl.text ?? ""
            slug = titleEl["data-slug"] ?? ""
            topicId = titleEl["data-id"] ?? ""
        }

        let entries = doc.css("ul[id^=entry-item-list] > li").map(parseEntry)

        // Parse "show all" links
        var showAllLinks: [(text: String, link: String)] = []
        for el in doc.css("a[class^=showall more-data]") {
            if let text = el.text, let href = el["href"] {
                showAllLinks.append((text: text, link: href))
            }
        }

        let trackingValue = doc.at_css("#track-topic-link")?["data-tracked"]?.lowercased()
        let isTracked = trackingValue == "1" || trackingValue == "true"

        let pagination = PaginationParser.parse(html: html)

        return ParsedPage(
            title: title,
            slug: slug,
            topicId: topicId,
            entries: entries,
            pagination: pagination,
            showAllLinks: showAllLinks,
            isTracked: isTracked
        )
    }

    private static func parseEntry(_ item: Kanna.XMLElement) -> Entry {
        let favoriteCount = Int(item["data-favorite-count"] ?? "0") ?? 0
        let isFavorited = item["data-isfavorite"] == "true"
        let authorNick = item["data-author"] ?? ""
        let authorId = item["data-author-id"] ?? ""

        // Author avatar
        var avatarURL: String?
        if let img = item.at_css("img[src*=ekstat]"), let src = img["src"] {
            avatarURL = src.hasPrefix("//") ? "https:\(src)" : src
            // Skip default placeholder
            if avatarURL?.contains("default-profile-picture") == true { avatarURL = nil }
        }

        let markup = EntryRowMarkup(item: item)
        let imageURLs = UserProfileParser.extractImageURLs(from: markup.contentHTML)

        let flags = EntryFlags(item: item)
        return Entry(
            id: markup.id,
            contentHTML: markup.contentHTML,
            author: Author(id: authorId, nick: authorNick, avatarURL: avatarURL),
            date: markup.date,
            favoriteCount: favoriteCount,
            isFavorited: isFavorited,
            voteState: Entry.VoteState(isLiked: item["data-isliked"], isDisliked: item["data-isdisliked"]),
            authorId: authorId,
            imageURLs: imageURLs,
            seylerSlug: item["data-seyler-slug"].flatMap { $0.isEmpty ? nil : $0 },
            likeCount: flags.likeCount,
            canEdit: flags.canEdit,
            canDelete: flags.canDelete
        )
    }
}

struct EntryFlags {
    let likeCount: Int
    let canEdit: Bool
    let canDelete: Bool

    init(item: Kanna.XMLElement) {
        likeCount = Int(item["data-likecount"] ?? "") ?? 0
        let flags = Set((item["data-flags"] ?? "").split(separator: " "))
        canEdit = flags.contains("edit")
        canDelete = flags.contains("deleteself")
    }
}

struct EntryRowMarkup {
    let id: String
    let date: String
    let contentHTML: String

    init(item: Kanna.XMLElement) {
        var content = item.at_css("div[class^=content]")
        var permalink = item.at_css("a[class^=entry-date permalink]")
        let adjacentPermalink = "following-sibling::*[1][self::a[starts-with(@class, 'entry-date permalink')]]"
        // Older single-entry pages place both fields immediately after the author list.
        if content == nil, permalink == nil, item.at_xpath("../li[2]") == nil,
           let sibling = item.at_xpath("../following-sibling::*[1][self::div[starts-with(@class, 'content')]]"),
           let link = sibling.at_xpath(adjacentPermalink) {
            content = sibling
            permalink = link
        }
        contentHTML = content?.toHTML ?? ""
        date = permalink?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        id = permalink?["href"]?.replacingOccurrences(of: "/entry/", with: "") ?? ""
    }
}
