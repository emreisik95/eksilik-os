import Foundation

enum ProfileConnectionParser {
    static func parse(json: Data) throws -> [ProfileConnection] {
        var seen = Set<String>()
        return try JSONDecoder().decode([FollowListItem].self, from: json).compactMap { item in
            let username = item.nick.value.trimmingCharacters(in: .whitespacesAndNewlines)
            let profileLink = "/biri/" + username.replacingOccurrences(of: " ", with: "-")
            guard !username.isEmpty, seen.insert(profileLink).inserted else { return nil }

            return ProfileConnection(
                username: username,
                profileLink: profileLink,
                avatarURL: ImageURLNormalizer.avatar(item.picture ?? item.avatarURL),
                followsYou: item.followsYou ?? false,
                isFollowing: item.isFollowing ?? false
            )
        }
    }
}

private struct FollowListNick: Decodable {
    let value: String

    enum CodingKeys: String, CodingKey {
        case value = "Value"
    }
}

private struct FollowListItem: Decodable {
    let nick: FollowListNick
    let picture: String?
    let avatarURL: String?
    let followsYou: Bool?
    let isFollowing: Bool?

    enum CodingKeys: String, CodingKey {
        case nick = "Nick"
        case picture = "Picture"
        case avatarURL = "AvatarUrl"
        case followsYou = "IsFollowCurrentUser"
        case isFollowing = "IsBuddy"
    }
}
