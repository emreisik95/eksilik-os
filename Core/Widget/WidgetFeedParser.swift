import Foundation

/// The start of one entry, short enough for a widget.
struct WidgetEntryText: Codable, Equatable, Sendable {
    let title: String
    let text: String
    let author: String?
}

enum WidgetFeedParser {
    /// One page of the site's lists.
    static let itemLimit = 50
    private static let entryTextLimit = 900

    private static let anchor = #/(?is)<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>/#
    private static let countBadge = #/(?is)<small\b[^>]*>(.*?)</small>/#
    private static let debeCaption = #/(?is)<span\b[^>]*class\s*=\s*["'][^"']*caption[^"']*["'][^>]*>(.*?)</span>/#

    private static let pageTitle = #/(?is)<h1\b[^>]*data-title\s*=\s*"([^"]*)"/#
    private static let entryContent = #/(?is)<div\b[^>]*class\s*=\s*["']content["'][^>]*>(.*?)</div>/#
    private static let entryAuthor = #/(?is)<li\b[^>]*data-author\s*=\s*"([^"]*)"/#
    private static let lineBreak = #/(?i)<br\s*/?>|</p>/#

    static func parseTopics(html: String) -> [WidgetFeedItem] {
        guard let listStart = html.range(of: "topic-list", options: .caseInsensitive) else {
            return []
        }

        let list = String(html[listStart.lowerBound...])
        let items = anchorMatches(in: list).compactMap { link, body -> WidgetFeedItem? in
            guard link.hasPrefix("/"), !link.hasPrefix("/entry/") else { return nil }
            let metadata = body.firstMatch(of: countBadge).map { cleanText(String($0.output.1)) }
            let title = cleanText(body.replacing(countBadge, with: ""))
            guard !title.isEmpty else { return nil }

            return WidgetFeedItem(
                title: title,
                subtitle: nil,
                metadata: metadata?.isEmpty == false ? metadata : nil,
                link: link
            )
        }
        return Array(items.prefix(itemLimit))
    }

    static func parseDebe(html: String) -> [WidgetFeedItem] {
        let items = anchorMatches(in: html).compactMap { link, body -> WidgetFeedItem? in
            guard link.range(of: #"^/entry/\d+"#, options: .regularExpression) != nil,
                  let caption = body.firstMatch(of: debeCaption) else {
                return nil
            }

            let title = cleanText(String(caption.output.1))
            guard !title.isEmpty else { return nil }
            let directLink = link.components(separatedBy: "?").first ?? link
            return WidgetFeedItem(
                title: title,
                subtitle: "debe",
                metadata: nil,
                link: directLink
            )
        }
        return Array(items.prefix(itemLimit))
    }

    /// Reads the first entry of an entry page.
    static func parseEntry(html: String) -> WidgetEntryText? {
        guard let list = html.range(of: "entry-item-list") else { return nil }
        let section = html[list.lowerBound...]
        guard let content = section.firstMatch(of: entryContent) else { return nil }
        let text = String(content.output.1)
            .replacing(lineBreak, with: "\n")
            .components(separatedBy: "\n")
            .map(cleanText)
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        guard !text.isEmpty else { return nil }
        return WidgetEntryText(
            title: html.firstMatch(of: pageTitle).map { cleanText(String($0.output.1)) } ?? "",
            text: String(text.prefix(entryTextLimit)),
            author: section.firstMatch(of: entryAuthor).map { cleanText(String($0.output.1)) }
        )
    }

    /// "54" and the site's short form for thousands, "1,2b".
    static func count(_ label: String?) -> Int? {
        guard var digits = label?.trimmingCharacters(in: .whitespaces).lowercased(), !digits.isEmpty else { return nil }
        let isThousands = digits.hasSuffix("b")
        if isThousands { digits.removeLast() }
        guard isThousands else { return Int(digits.replacingOccurrences(of: ".", with: "")) }
        return Double(digits.replacingOccurrences(of: ",", with: ".")).map { Int(($0 * 1_000).rounded()) }
    }

    private static func anchorMatches(in html: String) -> [(String, String)] {
        html.matches(of: anchor).map { (String($0.output.1), String($0.output.2)) }
    }

    private static func cleanText(_ value: String) -> String {
        value
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'", options: .caseInsensitive)
            .replacingOccurrences(of: "&#x27;", with: "'", options: .caseInsensitive)
            .replacingOccurrences(of: "&#8217;", with: "’")
            .replacingOccurrences(of: "&#x2019;", with: "’", options: .caseInsensitive)
            .replacingOccurrences(of: "&rsquo;", with: "’", options: .caseInsensitive)
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
