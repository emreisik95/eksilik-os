import Foundation

/// The site's detailed topic search ("hayvan ara").
struct AdvancedSearchQuery: Hashable, Sendable {
    enum Sort: String, CaseIterable, Identifiable, Sendable {
        case topic = "Topic"
        case date = "Date"
        case count = "Count"

        var id: String { rawValue }

        var title: String {
            switch self {
            case .topic: return "alfabetik"
            case .date: return "yeniden eskiye"
            case .count: return "dolu dolu"
            }
        }
    }

    var keywords = ""
    var author = ""
    var from: Date?
    var until: Date?
    var niceOnly = false
    var favoritedOnly = false
    var sort: Sort = .date

    /// Sorting alone finds nothing in particular.
    var isSearchable: Bool {
        !Self.trimmed(keywords).isEmpty || !Self.trimmed(author).isEmpty
            || from != nil || until != nil || niceOnly || favoritedOnly
    }

    var title: String {
        let keywords = Self.trimmed(keywords)
        if !keywords.isEmpty { return keywords }
        let author = Self.trimmed(author)
        return author.isEmpty ? "arama sonuçları" : "@\(author)"
    }

    func path(page: Int) -> String {
        // A reversed range would find nothing, so read it the other way.
        var range = (from, until)
        if let from, let until, from > until { range = (until, from) }

        var items = [
            ("SearchForm.Keywords", Self.trimmed(keywords)),
            ("SearchForm.Author", Self.trimmed(author)),
            ("SearchForm.When.From", range.0.map(Self.day) ?? ""),
            ("SearchForm.When.To", range.1.map(Self.day) ?? ""),
            ("SearchForm.NiceOnly", niceOnly ? "true" : "false"),
            ("SearchForm.FavoritedOnly", favoritedOnly ? "true" : "false"),
            ("SearchForm.SortOrder", sort.rawValue),
        ]
        if page > 1 { items.append(("p", String(page))) }
        return "/basliklar/ara?" + items
            .map { "\($0.0)=\(QueryValueEncoder.encode($0.1))" }
            .joined(separator: "&")
    }

    private static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func day(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// `URLComponents` leaves `+` alone and servers read it as a space, which
/// turns a search for "c++" into one for "c".
enum QueryValueEncoder {
    private static let allowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    static func encode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}
