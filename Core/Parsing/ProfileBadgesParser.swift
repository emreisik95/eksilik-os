import Foundation
import Kanna

enum ProfileBadgesParser {
    /// `nil` when the page is not a badges page, so a changed page is not
    /// shown as an author without badges.
    static func parse(html: String) -> ProfileBadges? {
        guard let doc = HTMLParser.parse(html),
              doc.at_css("#badges-container, #user-badges, #selected-badges") != nil else { return nil }
        return ProfileBadges(
            featured: badges(in: doc, list: "#selected-badges"),
            all: badges(in: doc, list: "#user-badges")
        )
    }

    private static func badges(in doc: HTMLDocument, list: String) -> [UserBadge] {
        var seen: Set<String> = []
        return doc.css("\(list) > li").compactMap { item in
            guard let badge = item.at_css("a.user-profile-badge-item") else { return nil }
            let name = clean(badge["data-name"] ?? item.at_css("p")?.text)
            let id = badge["data-id"] ?? item["data-id"] ?? name
            guard !name.isEmpty, seen.insert(id).inserted else { return nil }
            let link = clean(badge["data-link"])
            return UserBadge(
                id: id,
                name: name,
                detail: clean(badge["data-title"]),
                imageURL: badge.at_css("img")?["src"].flatMap(ImageURLNormalizer.normalize)?.absoluteString,
                link: link.isEmpty ? nil : link
            )
        }
    }

    private static func clean(_ text: String?) -> String {
        (text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
