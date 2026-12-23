import Foundation
import Kanna

struct UserProfileParser {
    static func parse(html: String) -> UserProfile {
        guard let doc = HTMLParser.parse(html) else {
            return emptyProfile()
        }

        // Username — h1#user-profile-title[data-nick]
        let nick = doc.at_css("h1#user-profile-title")?["data-nick"]
            ?? doc.at_css("h1#user-profile-title")?.text?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? ""

        // Avatar — img inside #profile-logo with ekstat.com/profiles src
        var avatarURL: String?
        if let img = doc.at_css("div#profile-logo img"), let src = img["src"], src.contains("ekstat.com/profiles") {
            avatarURL = src.hasPrefix("//") ? "https:\(src)" : src
        }

        // Bio — p.muted (e.g. "bıçkın (495)")
        let bio = doc.at_css("p.muted")?.text?.trimmingCharacters(in: .whitespacesAndNewlines)

        // Badges — a.user-profile-badge-item with child img
        var badges: [UserProfile.Badge] = []
        for a in doc.css("a.user-profile-badge-item") {
            let name = a["data-name"] ?? a["title"] ?? ""
            if let img = a.at_css("img"), let src = img["src"] {
                let url = src.hasPrefix("//") ? "https:\(src)" : src
                badges.append(UserProfile.Badge(name: name, imageURL: url))
            }
        }

        // Stats — exact IDs
        let entryCount = Int(doc.at_css("span#entry-count-total")?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
        let followerCount = Int(doc.at_css("span#user-follower-count")?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
        let followingCount = Int(doc.at_css("span#user-following-count")?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
        let followerLink = doc.css("a[href]")
            .first { $0.at_css("#user-follower-count") != nil }?["href"]
            .flatMap(safeRelativePath)
        let followingLink = doc.css("a[href]")
            .first { $0.at_css("#user-following-count") != nil }?["href"]
            .flatMap(safeRelativePath)

        // Join date — div.recorddate text content (e.g. "şubat 1999")
        var joinDate: String?
        if let el = doc.at_css("div.recorddate") {
            // Text includes SVG icon text, strip it — just get the date portion
            let raw = el.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !raw.isEmpty {
                joinDate = raw
            }
        }

        return UserProfile(
            nick: nick,
            avatarURL: avatarURL,
            bio: bio,
            isVerified: doc.at_css("div#verified-badge") != nil,
            badges: badges,
            entryCount: entryCount,
            followerCount: followerCount,
            followingCount: followingCount,
            followerLink: followerLink,
            followingLink: followingLink,
            joinDate: joinDate,
            entries: [], // Entries loaded separately via tab endpoints
            relations: relations(in: doc)
        )
    }

    /// Parse entry list pages for profile tabs (son-entryleri, favori-entryleri, etc.)
    static func parseProfileEntries(html: String) -> [UserProfile.ProfileEntry] {
        guard let doc = HTMLParser.parse(html) else { return [] }

        var entries: [UserProfile.ProfileEntry] = []

        let entryItems = doc.css("ul[id^=entry-item-list] > li")
        let topicTitles = doc.css("h1[id^=title]")

        for (index, item) in entryItems.enumerated() {
            let authorNick = item["data-author"] ?? ""
            let authorId = item["data-author-id"] ?? ""
            let favoriteCount = Int(item["data-favorite-count"] ?? "0") ?? 0
            let isFavorited = item["data-isfavorite"] == "true"
            let markup = EntryRowMarkup(item: item)

            // Pinned entry check
            let isPinned = item.at_css("div[class*=pinned-icon]") != nil

            // Extract image URLs from content
            let imageURLs = extractImageURLs(from: markup.contentHTML)

            var topicTitle = ""
            var topicLink = ""
            if index < topicTitles.count {
                topicTitle = topicTitles[index]["data-title"] ?? topicTitles[index].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                topicLink = topicTitles[index]["data-slug"] ?? ""
            } else if let first = topicTitles.first {
                topicTitle = first["data-title"] ?? first.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                topicLink = first["data-slug"] ?? ""
            }

            let flags = EntryFlags(item: item)
            entries.append(UserProfile.ProfileEntry(
                id: markup.id,
                topicTitle: topicTitle,
                topicLink: topicLink,
                contentHTML: markup.contentHTML,
                author: authorNick,
                authorId: authorId,
                date: markup.date,
                favoriteCount: favoriteCount,
                isFavorited: isFavorited,
                voteState: Entry.VoteState(isLiked: item["data-isliked"], isDisliked: item["data-isdisliked"]),
                isPinned: isPinned,
                imageURLs: imageURLs,
                likeCount: flags.likeCount,
                canEdit: flags.canEdit,
                canDelete: flags.canDelete
            ))
        }

        return entries
    }

    /// Extract image URLs from HTML content (img src and links to image files)
    static func extractImageURLs(from html: String) -> [String] {
        let range = NSRange(html.startIndex..., in: html)
        var candidates: [(location: Int, value: String, requiresImageExtension: Bool)] = []
        let patterns: [(NSRegularExpression?, Bool)] = [
            (try? NSRegularExpression(pattern: #"<img[^>]+src\s*=\s*["']([^"']+)["']"#, options: .caseInsensitive), false),
            (try? NSRegularExpression(pattern: #"<a[^>]+href\s*=\s*["']([^"']+)["']"#, options: .caseInsensitive), true),
        ]

        for (pattern, requiresImageExtension) in patterns {
            guard let pattern else { continue }
            for match in pattern.matches(in: html, range: range) {
                if let urlRange = Range(match.range(at: 1), in: html) {
                    candidates.append((match.range.location, String(html[urlRange]), requiresImageExtension))
                }
            }
        }

        let ordered = candidates.sorted { $0.location < $1.location }.compactMap { candidate -> String? in
            guard let url = ImageURLNormalizer.normalize(candidate.value),
                  !url.absoluteString.contains("eksisozluk.com/Content"),
                  !url.absoluteString.localizedCaseInsensitiveContains("logo"),
                  !candidate.requiresImageExtension || ImageURLNormalizer.isImageURL(candidate.value) else {
                return nil
            }
            return url.absoluteString
        }
        return ImageURLNormalizer.normalizeStrings(ordered)
    }

    /// Another author's profile links each relation; one's own has none.
    private static func relations(in doc: HTMLDocument) -> [ProfileRelation] {
        ProfileRelation.Kind.allCases.compactMap { kind in
            guard let link = doc.at_css("a#\(kind.elementID)"),
                  let addURL = link["data-add-url"],
                  let id = TopicRequest(link: addURL).path.components(separatedBy: "/").last,
                  !id.isEmpty, id.allSatisfy(\.isNumber) else { return nil }
            return ProfileRelation(kind: kind, authorID: id, isActive: link["data-added"] == "true")
        }
    }

    private static func emptyProfile() -> UserProfile {
        UserProfile(nick: "", avatarURL: nil, bio: nil, isVerified: false, badges: [], entryCount: 0,
                    followerCount: 0, followingCount: 0, joinDate: nil, entries: [])
    }

    private static func safeRelativePath(_ value: String) -> String? {
        guard value.hasPrefix("/"), !value.hasPrefix("//") else { return nil }
        return value
    }
}
