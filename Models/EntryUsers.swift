import Foundation

/// The authors who favourited or liked one entry. The site shows likers only
/// for one's own entries.
struct EntryUsers: Equatable, Sendable {
    enum Kind: String, Hashable, Sendable {
        case favorites = "favorileyenler"
        case likes = "begenenler"

        var title: String { self == .favorites ? "favorileyenler" : "şükela verenler" }
    }

    var nicks: [String]
    /// The site's closing line, which counts rookies without naming them.
    var note: String?
}
