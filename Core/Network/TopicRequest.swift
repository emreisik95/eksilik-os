import Foundation

struct TopicQueryItem: Codable, Hashable, Sendable {
    let name: String
    let value: String?
}

struct TopicRequest: Codable, Hashable, Sendable {
    private(set) var path: String
    private(set) var queryItems: [TopicQueryItem]

    init(link: String) {
        let normalized = link.trimmingCharacters(in: .whitespacesAndNewlines)
        let components = URLComponents(string: normalized)

        if let components {
            path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            queryItems = (components.queryItems ?? []).map {
                TopicQueryItem(name: $0.name, value: $0.value)
            }
        } else {
            let parts = normalized.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            path = String(parts.first ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            queryItems = []
        }
    }

    var pathAndQuery: String {
        guard !queryItems.isEmpty else { return path }

        var components = URLComponents()
        components.queryItems = queryItems.map { URLQueryItem(name: $0.name, value: $0.value) }
        guard let query = components.percentEncodedQuery, !query.isEmpty else { return path }
        return "\(path)?\(query)"
    }

    /// The page's own address. Filters, page numbers and tracking values that
    /// happened to be in the opened link stay out of what gets shared.
    var shareURL: URL? {
        guard !path.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "eksisozluk.com"
        components.path = "/" + path
        return components.url
    }

    var entryFilter: EntryFilter {
        EntryFilter.inferred(from: queryItems)
    }

    func settingPage(_ page: Int?) -> TopicRequest {
        var copy = self
        copy.queryItems.removeAll { $0.name.caseInsensitiveCompare("p") == .orderedSame }
        if let page {
            copy.queryItems.append(TopicQueryItem(name: "p", value: String(max(1, page))))
        }
        return copy
    }

    func applying(filter: EntryFilter) -> TopicRequest {
        var copy = self
        copy.queryItems = filter.queryItems
        return copy
    }

    func replacingPath(_ newPath: String) -> TopicRequest {
        var copy = self
        copy.path = TopicRequest(link: newPath).path
        return copy
    }

    func replacingTopic(slug: String, id: String) -> TopicRequest {
        let normalizedSlug = TopicRequest(link: slug).path
        guard !normalizedSlug.isEmpty else { return self }
        guard !id.isEmpty else { return replacingPath(normalizedSlug) }

        let baseSlug = normalizedSlug.replacingOccurrences(
            of: #"--\d+$"#,
            with: "",
            options: .regularExpression
        )
        return replacingPath("\(baseSlug)--\(id)")
    }
}
