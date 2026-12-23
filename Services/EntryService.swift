import Foundation

struct EntryService {
    private let client: HTTPClient

    init(client: HTTPClient = .shared) {
        self.client = client
    }

    func fetchEntries(request: TopicRequest) async throws -> EntryPageParser.ParsedPage {
        let html = try await client.fetchHTML(for: .topic(slug: request.pathAndQuery, page: nil))
        let username = await SessionManager.shared.username
        await SessionManager.shared.updateFromHTML(html)
        return EntryPageParser.parse(html: html, currentUsername: username)
    }

    func fetchEntriesAtPage(request: TopicRequest, page: Int) async throws -> EntryPageParser.ParsedPage {
        try await fetchEntries(request: request.settingPage(page))
    }

    func fetchEntry(id: String) async throws -> Entry {
        let page = try await fetchEntries(request: TopicRequest(link: "/entry/\(id)"))
        guard let entry = page.entries.first(where: { $0.id == id }) else { throw NetworkError.notFound }
        return entry
    }

    func fetchUsers(_ kind: EntryUsers.Kind, entryID: String) async throws -> EntryUsers {
        var users = try await fetchUserList(kind, entryID: entryID)
        // The site opens the rookies with a second request; without it their
        // number still stands in the note.
        if users.hasUnlistedRookies,
           let rookies = try? await fetchUserList(.rookieFavorites, entryID: entryID), !rookies.nicks.isEmpty {
            users.rookies = rookies.nicks
            users.note = nil
        }
        return users
    }

    private func fetchUserList(_ kind: EntryUsers.Kind, entryID: String) async throws -> EntryUsers {
        EntryUsersParser.parse(html: try await client.fetchHTML(for: .entryUsers(kind, entryID: entryID)))
    }

    func favorite(entryId: String) async throws {
        try await client.post(endpoint: .favoriteEntry, body: ["entryId": entryId])
    }

    func unfavorite(entryId: String) async throws {
        try await client.post(endpoint: .unfavoriteEntry, body: ["entryId": entryId])
    }

    func vote(entryId: String, rate: Int) async throws {
        try await client.post(endpoint: .voteEntry, body: ["Id": entryId, "rate": "\(rate)"])
    }

    func removeVote(entryId: String, rate: Int) async throws {
        try await client.post(endpoint: .removeVote, body: ["Id": entryId, "rate": "\(rate)"])
    }

    func blockUser(authorId: String) async throws {
        try await client.post(
            endpoint: .blockUser,
            body: ["Id": authorId, "r": "m"]
        )
    }

    func fetchTopicCreator(topicID: String) async throws -> TopicCreator {
        let html = try await client.fetchHTML(for: .topicCreator(topicID: topicID))
        guard let creator = ProfileExtrasParser.parseTopicCreator(html: html) else {
            throw NetworkError.decodingFailed
        }
        return creator
    }

    func deleteEntry(id: String) async throws {
        try await client.post(endpoint: .deleteEntry, body: ["Id": id])
    }

    func trackTopic(id: String) async throws {
        try await client.post(endpoint: .trackTopic(id: id), body: [:])
    }

    func untrackTopic(id: String) async throws {
        try await client.post(endpoint: .untrackTopic(id: id), body: [:])
    }

    func createEntry(content: String, title: String, returnURL: String, id: String, token: String) async throws {
        try await client.post(
            endpoint: .createEntry,
            body: [
                "Content": content,
                "Title": title,
                "ReturnUrl": returnURL,
                "Id": id
            ],
            csrfToken: token
        )
    }

    func fetchEditForm(entryID: String) async throws -> EntryEditForm? {
        AuthParser.parseEntryEditForm(html: try await client.fetchHTML(for: .editEntry(id: entryID)))
    }

    func saveEdit(_ form: EntryEditForm, content: String) async throws {
        let (data, _) = try await client.post(
            endpoint: .saveEntryEdit(id: form.id),
            body: [
                "Title": form.title,
                "Id": form.id,
                "ReturnUrl": form.returnURL,
                "InputStartTime": form.startedAt,
                "Content": content,
            ],
            csrfToken: form.token
        )
        // The site answers a refused edit with the form again, not with an error.
        if let html = String(data: data, encoding: .utf8), AuthParser.parseEntryEditForm(html: html) != nil {
            throw EntryEditError.refused
        }
    }

    func fetchEntryFormFields(link: String) async throws -> (token: String, title: String, id: String, returnURL: String)? {
        let html = try await client.fetchHTML(for: .topic(slug: link, page: nil))
        return AuthParser.parseEntryFormFields(html: html)
    }
}

enum EntryEditError: LocalizedError {
    case refused

    var errorDescription: String? { "site değişikliği kabul etmedi, taslağın duruyor" }
}
