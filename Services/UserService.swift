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

    func fetchProfileConnections(path: String, page: Int = 1) async throws -> [ProfileConnection] {
        let data = try await client.fetchJSON(for: .profileConnections(path: path, page: page))
        guard let people = try? ProfileConnectionParser.parse(json: data) else {
            throw NetworkError.decodingFailed
        }
        return people
    }

    func fetchProfileExtra(_ kind: ProfileExtraKind, username: String) async throws -> [ProfileExtraItem] {
        let html = try await client.fetchHTML(for: .profileExtra(kind, username: username))
        guard let items = ProfileExtrasParser.parse(html: html, kind: kind) else {
            throw NetworkError.decodingFailed
        }
        return items
    }

    func fetchBadges(username: String) async throws -> ProfileBadges {
        let html = try await client.fetchHTML(for: .badges(username: username))
        guard let badges = ProfileBadgesParser.parse(html: html) else {
            throw NetworkError.decodingFailed
        }
        return badges
    }

    func fetchRelatedAuthors(_ kind: ProfileRelation.Kind, page: Int) async throws -> [RelatedAuthor] {
        let data = try await client.fetchJSON(for: .relationList(kind, page: page))
        guard let authors = try? ProfileExtrasParser.parseRelatedAuthors(json: data) else {
            throw NetworkError.decodingFailed
        }
        return authors
    }

    func setRelation(_ kind: ProfileRelation.Kind, authorID: String, isActive: Bool) async throws {
        guard isActive else {
            _ = try await client.post(endpoint: .removeRelation(kind, authorID: authorID), body: [:])
            return
        }
        let (data, _) = try await client.post(endpoint: .addRelation(kind, authorID: authorID), body: [:])
        let response = String(bytes: data, encoding: .utf8) ?? ""
        if let message = ProfileRelationOutcome.failureMessage(for: response) {
            throw ProfileRelationError(message: message)
        }
    }

    func performAction(url: String) async throws {
        let html = try await client.fetchHTML(for: .topic(slug: url, page: nil))
        _ = html
    }
}

struct ProfileRelationError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
