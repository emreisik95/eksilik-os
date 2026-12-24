import Foundation

struct ProfileBadges: Equatable, Sendable {
    /// The few the author chose to show on the profile.
    let featured: [UserBadge]
    let all: [UserBadge]

    var isEmpty: Bool { featured.isEmpty && all.isEmpty }
}

struct UserBadge: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let detail: String
    let imageURL: String?
    /// Where the site sends a tap, usually the topic the badge is about.
    let link: String?
}
