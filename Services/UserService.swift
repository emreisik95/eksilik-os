import Foundation

struct UserService {
    private let client: HTTPClient

    init(client: HTTPClient = .shared) {
        self.client = client
    }

    func fetchProfile(username: String) async throws -> UserProfile {
        let encoded = username.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? username
        let html = try await client.fetchHTML(for: .profile(username: encoded))
        await SessionManager.shared.updateFromHTML(html)
        let profile = UserProfileParser.parse(html: html)
        await SessionManager.shared.updateProfileIdentity(
            username: profile.nick,
            avatarURL: profile.avatarURL
        )
        return profile
    }

    func fetchProfileEntries(
        username: String, filter: String, page: Int = 1
    ) async throws -> [UserProfile.ProfileEntry] {
        let encoded = username.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? username
        let html = try await client.fetchHTML(for: .profileEntries(username: encoded, filter: filter, page: page))
        return UserProfileParser.parseProfileEntries(html: html)
    }

    func fetchProfileConnections(path: String) async throws -> [ProfileConnection] {
        let html = try await client.fetchHTML(for: .profileConnections(path: path))
        return ProfileConnectionParser.parse(html: html)
    }

    func performAction(url: String) async throws {
        let html = try await client.fetchHTML(for: .topic(slug: url, page: nil))
        _ = html
    }
}
