import Foundation

/// The authors who favourited or liked one entry. The site shows likers only
/// for one's own entries.
struct EntryUsers: Equatable, Sendable {
    enum Kind: String, Hashable, Sendable {
        case favorites = "favorileyenler"
        /// Asked for separately once the first list says there are any.
        case rookieFavorites = "caylakfavorites"
        case likes = "begenenler"

        var title: String { self == .likes ? "şükela verenler" : "favorileyenler" }
    }

    var nicks: [String]
    var rookies: [String] = []
    /// The site's closing line, which counts people without naming them.
    var note: String?
    /// The list ends with a link to the rookies instead of naming them.
    var hasUnlistedRookies = false

    var isEmpty: Bool { nicks.isEmpty && rookies.isEmpty && note == nil }

    func matching(_ query: String) -> EntryUsers {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return self }
        var matches = self
        matches.nicks = nicks.filter { $0.localizedCaseInsensitiveContains(needle) }
        matches.rookies = rookies.filter { $0.localizedCaseInsensitiveContains(needle) }
        matches.note = nil
        return matches
    }
}
