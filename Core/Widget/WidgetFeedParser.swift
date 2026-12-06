import Foundation

enum WidgetFeedParser {
    private static let anchor = #/(?is)<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>/#
    private static let countBadge = #/(?is)<small\b[^>]*>(.*?)</small>/#
    private static let debeCaption = #/(?is)<span\b[^>]*class\s*=\s*["'][^"']*caption[^"']*["'][^>]*>(.*?)</span>/#

    static func parseTopics(html: String) -> [WidgetFeedItem] {
        guard let listStart = html.range(of: "topic-list", options: .caseInsensitive) else {
            return []
        }

        return anchorMatches(in: String(html[listStart.lowerBound...])).compactMap { link, body in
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
    }

    static func parseDebe(html: String) -> [WidgetFeedItem] {
        anchorMatches(in: html).compactMap { link, body in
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
    }

    private static func anchorMatches(in html: String) -> [(String, String)] {
        html.matches(of: anchor).prefix(20).map { (String($0.output.1), String($0.output.2)) }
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
