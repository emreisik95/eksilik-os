import Foundation
import Kanna

enum StatisticsParser {
    /// `nil` when nothing on the page looks like the index, so that a changed
    /// page reads as an error and not as a site without statistics.
    static func parseIndex(html: String) -> [StatisticsSection]? {
        guard let doc = HTMLParser.parse(html) else { return nil }
        var sections: [StatisticsSection] = []
        var heading = ""
        for element in doc.css("#content-body h3, #content-body ul.index-list") {
            if element.tagName?.lowercased() == "h3" {
                heading = clean(element.text)
                continue
            }
            let links = element.css("a[href]").compactMap { link -> StatisticsSection.Link? in
                guard let path = link["href"], path.hasPrefix("/"), !path.hasPrefix("//") else { return nil }
                let title = withoutArrow(clean(link.text))
                return title.isEmpty ? nil : StatisticsSection.Link(title: title, path: path)
            }
            if !links.isEmpty {
                sections.append(StatisticsSection(id: sections.count, title: heading, links: links))
            }
            heading = ""
        }
        return sections.isEmpty ? nil : sections
    }

    static func parseList(html: String) -> StatisticsPage? {
        guard let doc = HTMLParser.parse(html), let list = doc.at_css("#content-body ol.stats") else { return nil }
        let rows = list.css("li").enumerated().compactMap { index, item -> StatisticsPage.Row? in
            let link = item.at_css("a[href]")
            let title = clean((item.at_css("span.caption") ?? link)?.text)
            guard !title.isEmpty else { return nil }
            return StatisticsPage.Row(
                id: index + 1,
                title: title,
                value: optional(clean(item.at_css("span.value")?.text)),
                detail: optional(clean(item.at_css("div.detail")?.text)),
                target: link?["href"].flatMap(target)
            )
        }
        return StatisticsPage(
            heading: clean(doc.at_css("#content-body h1")?.text),
            note: optional(clean(doc.at_css("#content-body p")?.text)),
            rows: rows
        )
    }

    /// Entries are linked as a title search ending in `/#id`, encoded or not.
    /// Read as a search, that would open the topic and not the entry.
    static func target(for link: String) -> StatisticsPage.Target? {
        let decoded = link.removingPercentEncoding ?? link
        if let range = decoded.range(of: #"#\d+$"#, options: .regularExpression) {
            return .entry(id: String(decoded[range].dropFirst()))
        }
        return link.isEmpty ? nil : .link(link)
    }

    private static func withoutArrow(_ text: String) -> String {
        text.hasSuffix("»") ? clean(String(text.dropLast())) : text
    }

    private static func optional(_ text: String) -> String? { text.isEmpty ? nil : text }

    private static func clean(_ text: String?) -> String {
        (text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
