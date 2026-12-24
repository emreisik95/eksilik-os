import Foundation
import Kanna

enum EntryUsersParser {
    static func parse(html: String) -> EntryUsers {
        guard let doc = HTMLParser.parse(html) else { return EntryUsers(nicks: [], note: nil) }
        var seen = Set<String>()
        let nicks = doc.css("li > a[href^='/biri/']").compactMap { link -> String? in
            let text = clean(link.text)
            let nick = text.hasPrefix("@") ? String(text.dropFirst()) : text
            return !nick.isEmpty && seen.insert(nick).inserted ? nick : nil
        }
        let note = clean(doc.at_css("li.separated")?.text)
        return EntryUsers(
            nicks: nicks,
            note: note.isEmpty ? nil : note,
            hasUnlistedRookies: doc.at_css("#show-caylak-favs-link") != nil
        )
    }

    private static func clean(_ text: String?) -> String {
        (text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
