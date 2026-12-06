import Foundation
import Kanna

struct TopicListParser {
    static func parse(html: String, isBlocked: ((String) -> Bool)? = nil) -> [Topic] {
        guard let doc = HTMLParser.parse(html) else { return [] }
        var topics: [Topic] = []

        // Try multiple selector patterns
        let selectors = [
            "ul[class^=topic-list partial mobile] li a",
            "ul[class^=topic-list partial] li a",
            "ul[class*=topic-list] li a",
            "section[id=content-body] ul li a",
        ]

        for selector in selectors {
            let elements = Array(doc.css(selector))
            if elements.isEmpty { continue }

            for element in elements {
                guard let link = element["href"] else { continue }

                let entryCount = element.at_css("small")?.text
                    ?? element.at_css(".detail")?.text
                    ?? ""

                // The count can also occur in the title (e.g. "formula 1").
                let titleNodes = ".//text()[not(ancestor::small) and "
                    + "not(ancestor::*[contains(concat(' ', normalize-space(@class), ' '), ' detail ')])]"
                let title = element.xpath(titleNodes).compactMap(\.text).joined()
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                // Skip blocked topics
                if let isBlocked = isBlocked, isBlocked(title) { continue }

                let slug = link.components(separatedBy: "--").first?
                    .replacingOccurrences(of: "/", with: "") ?? ""
                let id = link.components(separatedBy: "--").last ?? link

                topics.append(Topic(
                    id: id,
                    title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                    slug: slug,
                    entryCount: entryCount.trimmingCharacters(in: .whitespacesAndNewlines),
                    link: link
                ))
            }
            if !topics.isEmpty { break }
        }

        return topics
    }

    /// Legacy overload for backward compatibility (e.g. tests passing [String]).
    static func parse(html: String, blockedTopics: [String]) -> [Topic] {
        parse(html: html, isBlocked: { title in
            blockedTopics.contains(where: { title.contains($0) })
        })
    }

    static func parseActivityFeed(
        html: String,
        page: Int,
        isBlocked: ((String) -> Bool)? = nil
    ) -> [Topic] {
        guard let doc = HTMLParser.parse(html),
              !Array(doc.css("ul[class*=topic-list] li a")).isEmpty else {
            return []
        }

        return parse(html: html, isBlocked: isBlocked)
            .enumerated()
            .map { index, topic in
                Topic(
                    id: "activity-\(max(1, page))-\(index)-\(topic.id)",
                    title: topic.title,
                    slug: topic.slug,
                    entryCount: topic.entryCount,
                    link: topic.link
                )
            }
    }
}
