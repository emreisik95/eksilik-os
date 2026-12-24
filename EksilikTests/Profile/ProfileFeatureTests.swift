import XCTest
@testable import EksilikApp

private let profilePage = """
    <h1 id="user-profile-title" data-nick="örnek yazar"></h1>
    <p class="muted">okur</p><div id="verified-badge"></div>
    <span id="entry-count-total">12</span><div class="recorddate">mart 2020</div>
    """

private func rows(_ ids: String...) -> String {
    let items = ids.map { id in
        """
        <li data-author="örnek yazar" data-author-id="10" data-favorite-count="3">
        <div class="content">yazı \(id)</div><a class="entry-date permalink" href="/entry/\(id)">bugün</a></li>
        """
    }.joined()
    return "<h1 id='title' data-title='konu' data-slug='konu--2'></h1><ul id='entry-item-list'>\(items)</ul>"
}

private func reply(_ html: String = "", status: Int = 200) -> BrowserFetchResponse {
    BrowserFetchResponse(data: Data(html.utf8), statusCode: status, headers: [:])
}

private func pageNumber(_ request: URLRequest) -> String? {
    request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
        .queryItems?.first(where: { $0.name == "p" })?.value
}

private actor ProfileRequests {
    private(set) var requests: [URLRequest] = []

    func record(_ request: URLRequest) {
        requests.append(request)
    }
}

private actor PausedResponse {
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false

    func wait(_ started: XCTestExpectation) async {
        if released { return }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            started.fulfill()
        }
    }

    func finish() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
final class ProfileFeatureTests: XCTestCase {
    private func client(fetch: @escaping @Sendable (URLRequest) async -> BrowserFetchResponse) -> HTTPClient {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return HTTPClient(session: session, browserFetch: { request in await fetch(request) })
    }

    private func model(fetch: @escaping @Sendable (URLRequest) async -> BrowserFetchResponse) -> UserProfileViewModel {
        let transport = client(fetch: fetch)
        return UserProfileViewModel(
            username: "örnek yazar", userService: UserService(client: transport),
            entryService: EntryService(client: transport)
        )
    }

    func testLoadRefreshTabsStatsAndDuplicatePagesUseActualParsedDocuments() async throws {
        let record = ProfileRequests()
        let model = model { request in
            await record.record(request)
            switch request.url?.path {
            case "/biri/örnek yazar": return reply(profilePage)
            case "/son-entryleri": return pageNumber(request) == "1" ? reply(rows("1", "1")) : reply(rows("1", "2"))
            case "/favori-entryleri": return reply(rows("3"))
            case "/en-begenilenleri": return reply(rows("4"))
            case "/gorselleri": return reply(rows())
            default: return reply(status: 404)
            }
        }
        await model.loadProfile()
        let profile = try XCTUnwrap(model.profile)
        XCTAssertEqual(profile.nick, "örnek yazar")
        XCTAssertEqual(profile.entryCount, 12)
        XCTAssertEqual(profile.bio, "okur")
        XCTAssertEqual(profile.joinDate, "mart 2020")
        XCTAssertTrue(profile.isVerified)
        XCTAssertEqual(profile.entries.map(\.id), ["1"])
        XCTAssertTrue(profile.entries.first?.parsedContent?.string.contains("yazı 1") == true)
        await model.loadProfile()
        await model.selectTab(.entries)
        await model.loadMoreEntries()
        XCTAssertEqual(model.profile?.entries.map(\.id), ["1", "2"])
        await model.loadMoreEntries()
        XCTAssertFalse(model.hasMoreEntries)
        await model.loadMoreEntries()
        await model.selectTab(.favorites)
        XCTAssertEqual(model.profile?.entries.map(\.id), ["3"])
        await model.loadStatsFilter("en-begenilenleri")
        XCTAssertEqual(model.profile?.entries.map(\.id), ["4"])
        await model.selectTab(.images)
        XCTAssertFalse(model.hasMoreEntries)
        await model.refreshProfile()
        XCTAssertEqual(model.profile?.entries.count, 0)
        let requests = await record.requests
        XCTAssertEqual(requests.compactMap(\.url?.path).filter { $0.hasPrefix("/biri/") }.count, 2)
        let pages = requests.filter { $0.url?.path == "/son-entryleri" }
        XCTAssertEqual(pages.compactMap(pageNumber), ["1", "2", "3"])
        for request in pages {
            let url = try XCTUnwrap(request.url)
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            XCTAssertEqual(query?.first(where: { $0.name == "nick" })?.value, "örnek yazar")
        }
        XCTAssertNil(model.error)
        XCTAssertFalse(model.isLoading)
        XCTAssertFalse(model.isLoadingEntries)
        XCTAssertFalse(model.isLoadingMore)
    }

    func testOldPageResponseCannotOverwriteAChangedFilterOrUnlockItsPendingPage() async {
        let oldStarted = expectation(description: "old page")
        let newStarted = expectation(description: "new page")
        let oldPage = PausedResponse()
        let newPage = PausedResponse()
        let requests = ProfileRequests()
        let model = model { request in
            await requests.record(request)
            if request.url?.path.hasPrefix("/biri/") == true { return reply(profilePage) }
            if request.url?.path == "/favori-entryleri" {
                if pageNumber(request) == "1" { return reply(rows("7")) }
                await newPage.wait(newStarted)
                return reply(rows("8"))
            }
            if pageNumber(request) == "2" {
                await oldPage.wait(oldStarted)
                return reply(rows("2"))
            }
            return reply(rows("1"))
        }
        await model.loadProfile()
        let first = Task { await model.loadMoreEntries() }
        await fulfillment(of: [oldStarted], timeout: 5)
        await model.selectTab(.favorites)
        let second = Task { await model.loadMoreEntries() }
        await fulfillment(of: [newStarted], timeout: 5)
        await oldPage.finish()
        await first.value
        XCTAssertEqual(model.profile?.entries.map(\.id), ["7"])
        XCTAssertTrue(model.isLoadingMore)
        if model.isLoadingMore { await model.loadMoreEntries() }
        await newPage.finish()
        await second.value
        XCTAssertEqual(model.profile?.entries.map(\.id), ["7", "8"])
        XCTAssertFalse(model.isLoadingMore)
        let captured = await requests.requests
        XCTAssertEqual(captured.filter { pageNumber($0) == "2" }.count, 2)
    }

    func testVoteFavoriteAndDeleteUseCurrentRowAndSendExpectedRequests() async throws {
        let requests = ProfileRequests()
        let model = model { request in
            await requests.record(request)
            if request.httpMethod == "POST" { return reply() }
            return request.url?.path.hasPrefix("/biri/") == true ? reply(profilePage) : reply(rows("21"))
        }
        await model.loadProfile()
        let entry = try XCTUnwrap(model.profile?.entries.first)
        await model.toggleFavorite(for: entry)
        XCTAssertEqual(model.profile?.entries.first?.favoriteCount, 4)
        await model.toggleFavorite(for: entry)
        XCTAssertEqual(model.profile?.entries.first?.favoriteCount, 3)
        await model.vote(for: entry, rate: -1)
        XCTAssertEqual(model.profile?.entries.first?.voteState, .downvoted)
        await model.vote(for: entry, rate: -1)
        XCTAssertEqual(model.profile?.entries.first?.voteState, Entry.VoteState.none)
        await model.vote(for: entry, rate: 1)
        XCTAssertEqual(model.profile?.entries.first?.voteState, .upvoted)
        await model.deleteEntry(id: entry.id)
        await model.toggleFavorite(for: entry)
        await model.vote(for: entry, rate: 1)
        XCTAssertEqual(model.profile?.entries.count, 0)
        let posts = await requests.requests.filter { $0.httpMethod == "POST" }
        XCTAssertEqual(posts.compactMap(\.url?.path), [
            "/entry/favla", "/entry/favlama", "/entry/vote", "/entry/removevote", "/entry/vote", "/entry/sil",
        ])
        XCTAssertEqual(String(data: try XCTUnwrap(posts.first?.httpBody), encoding: .utf8), "entryId=21")
    }

    func testPendingActionsCannotUpdateAnotherTabsRow() async throws {
        for vote in [true, false] {
            let started = expectation(description: "action began")
            let pending = PausedResponse()
            let model = model { request in
                if request.httpMethod == "POST" {
                    await pending.wait(started)
                    return reply()
                }
                if request.url?.path.hasPrefix("/biri/") == true { return reply(profilePage) }
                return request.url?.path == "/favori-entryleri" ? reply(rows("90")) : reply(rows("21"))
            }
            await model.loadProfile()
            let original = try XCTUnwrap(model.profile?.entries.first)
            let action = Task {
                if vote { await model.vote(for: original, rate: 1) } else { await model.toggleFavorite(for: original) }
            }
            await fulfillment(of: [started], timeout: 5)
            await model.selectTab(.favorites)
            await pending.finish()
            await action.value
            let remaining = try XCTUnwrap(model.profile?.entries.first)
            XCTAssertEqual(remaining.id, "90")
            XCTAssertEqual(remaining.voteState, .none)
            XCTAssertFalse(remaining.isFavorited)
            XCTAssertEqual(remaining.favoriteCount, 3)
        }
    }

    func testFailedLoadsAndMutationsKeepDisplayedStateAndCanRetry() async throws {
        let requests = ProfileRequests()
        let model = model { request in
            await requests.record(request)
            let count = await requests.requests.count
            if count == 1 || count >= 4 { return reply(status: 500) }
            return request.url?.path.hasPrefix("/biri/") == true ? reply(profilePage) : reply(rows("42"))
        }
        await model.loadProfile()
        XCTAssertNil(model.profile)
        XCTAssertNotNil(model.error)
        XCTAssertFalse(model.isLoading)
        await model.loadProfile()
        XCTAssertNil(model.error)
        let entry = try XCTUnwrap(model.profile?.entries.first)
        await model.loadMoreEntries()
        await model.toggleFavorite(for: entry)
        await model.vote(for: entry, rate: -1)
        await model.deleteEntry(id: entry.id)
        await model.selectTab(.favorites)
        let remaining = try XCTUnwrap(model.profile?.entries.first)
        XCTAssertEqual(remaining.id, entry.id)
        XCTAssertEqual(remaining.voteState, .none)
        XCTAssertEqual(remaining.favoriteCount, 3)
        XCTAssertFalse(remaining.isFavorited)
        XCTAssertEqual(model.error, NetworkError.requestFailed(statusCode: 500).localizedDescription)
        XCTAssertFalse(model.isLoadingEntries)
        XCTAssertFalse(model.isLoadingMore)
    }
}

extension ProfileFeatureTests {
    func testConnectionsLoadOnceAndForceRefreshPreservesPeopleOnError() async {
        let record = ProfileRequests()
        let client = client { request in
            await record.record(request)
            guard request.url?.path == "/follower" else { return reply(status: 404) }
            if await record.requests.count == 2 { return reply(status: 500) }
            return reply(#"[{"Nick": {"Value": "ay"}}]"#)
        }
        let view = ProfileConnectionsViewModel(
            path: "/takipci/yazar", title: "takipçiler", userService: UserService(client: client)
        )
        await view.load()
        await view.load()
        XCTAssertEqual(view.people.map(\.username), ["ay"])
        XCTAssertNil(view.error)
        await view.load(force: true)
        XCTAssertEqual(view.people.map(\.username), ["ay"])
        XCTAssertNotNil(view.error)
        await view.load(force: true)
        XCTAssertNil(view.error)
        XCTAssertFalse(view.isLoading)
        let requests = await record.requests
        XCTAssertEqual(requests.count, 3)
    }

    func testConnectionsPageUntilAnEmptyPageAndRetryAFailedOne() async {
        let record = ProfileRequests()
        let client = client { request in
            await record.record(request)
            switch await record.requests.count {
            case 1: return reply(#"[{"Nick": {"Value": "ay"}}, {"Nick": {"Value": "su"}}]"#)
            case 2: return reply(status: 500)
            case 3: return reply(#"[{"Nick": {"Value": "su"}}, {"Nick": {"Value": "yel"}}]"#)
            default: return reply("[]")
            }
        }
        let view = ProfileConnectionsViewModel(
            path: "/takip/yazar", title: "takip", userService: UserService(client: client)
        )
        await view.load()
        await view.loadMore()
        XCTAssertNotNil(view.error)
        XCTAssertTrue(view.hasMore)
        await view.loadMore()
        XCTAssertNil(view.error)
        XCTAssertEqual(view.people.map(\.username), ["ay", "su", "yel"])
        await view.loadMore()
        XCTAssertFalse(view.hasMore)
        await view.loadMore()

        let queries = await record.requests.map { $0.url?.query }
        XCTAssertEqual(queries, [1, 2, 2, 3].map { "nick=yazar&pageIndex=\($0)" })
    }

    func testRefreshingConnectionsWinsOverAPageStillLoading() async {
        let record = ProfileRequests()
        let paused = PausedResponse()
        let started = expectation(description: "The second page is on its way")
        let client = client { request in
            await record.record(request)
            switch await record.requests.count {
            case 1: return reply(#"[{"Nick": {"Value": "ay"}}]"#)
            case 2:
                await paused.wait(started)
                return reply(#"[{"Nick": {"Value": "eski"}}]"#)
            case 3: return reply(#"[{"Nick": {"Value": "su"}}]"#)
            default: return reply(#"[{"Nick": {"Value": "yel"}}]"#)
            }
        }
        let view = ProfileConnectionsViewModel(
            path: "/takip/yazar", title: "takip", userService: UserService(client: client)
        )
        await view.load()
        let stalePage = Task { await view.loadMore() }
        await fulfillment(of: [started], timeout: 5)

        await view.load(force: true)
        XCTAssertEqual(view.people.map(\.username), ["su"])
        await view.loadMore()
        XCTAssertEqual(view.people.map(\.username), ["su", "yel"])

        await paused.finish()
        await stalePage.value
        XCTAssertEqual(view.people.map(\.username), ["su", "yel"])
        XCTAssertNil(view.error)
        let queries = await record.requests.map { $0.url?.query }
        XCTAssertEqual(queries, [1, 2, 1, 2].map { "nick=yazar&pageIndex=\($0)" })
    }
}
