import XCTest
@testable import EksilikApp

@MainActor
final class EntryListFeatureTests: XCTestCase {
    private func model(fetch: @escaping HTTPClient.BrowserFetch) -> EntryListViewModel {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return EntryListViewModel(
            link: "/arsiv--1",
            entryService: EntryService(client: HTTPClient(session: session, browserFetch: fetch))
        )
    }

    private static let page = """
        <h1 id="title" data-title="arşiv" data-slug="arsiv" data-id="1"></h1>
        <ul id="entry-item-list"><li data-author="yazar" data-author-id="3" data-favorite-count="4">
        <div class="content">okunan içerik</div><a class="entry-date permalink" href="/entry/42">bugün</a>
        </li></ul><div class="pager" data-currentpage="1" data-pagecount="2"></div>
        """

    func testPageFilterAndSocialActionsUseRealRequestAndResponseContracts() async throws {
        let requests = EntryRequests()
        let page = Self.page
        let model = model { request in
            await requests.record(request)
            let body = request.url?.query?.contains("p=2") == true
                ? page.replacingOccurrences(of: "currentpage=\"1\"", with: "currentpage=\"2\"")
                : page
            return BrowserFetchResponse(data: Data(body.utf8), statusCode: 200, headers: [:])
        }
        await model.loadEntries()
        XCTAssertNil(model.error)
        XCTAssertEqual(model.title, "arşiv")
        XCTAssertEqual(model.offlineTotalPages, 2)
        let entry = try XCTUnwrap(model.entries.first)
        XCTAssertEqual(entry.id, "42")
        XCTAssertTrue(entry.parsedContent?.string.contains("okunan içerik") == true)
        await model.toggleFavorite(for: entry)
        XCTAssertEqual(model.entries.first?.favoriteCount, 5)
        await model.toggleFavorite(for: entry)
        XCTAssertEqual(model.entries.first?.favoriteCount, 4)
        await model.vote(for: entry, rate: 1)
        XCTAssertEqual(model.entries.first?.voteState, .upvoted)
        await model.vote(for: entry, rate: 1)
        XCTAssertEqual(model.entries.first?.voteState, Entry.VoteState.none)
        await model.vote(for: entry, rate: -1)
        XCTAssertEqual(model.entries.first?.voteState, .downvoted)
        await model.toggleTracking()
        XCTAssertTrue(model.isTracked)
        await model.toggleTracking()
        XCTAssertFalse(model.isTracked)
        await model.goToPage(2)
        XCTAssertEqual(model.pagination.currentPage, 2)
        await model.applyFilter(.nice)
        XCTAssertEqual(model.activeFilter, .nice)
        await model.deleteEntry(id: entry.id)
        XCTAssertTrue(model.entries.isEmpty)
        let posts = await requests.posts
        XCTAssertEqual(posts.compactMap(\.url?.path), [
            "/entry/favla", "/entry/favlama", "/entry/vote", "/entry/removevote", "/entry/vote",
            "/baslik/takip-et/1", "/baslik/takip-etme/1", "/entry/sil",
        ])
        let body = try XCTUnwrap(posts.first?.httpBody)
        XCTAssertEqual(String(data: body, encoding: .utf8), "entryId=42")
    }

    func testReplyToRemovedEntryCannotMutateAnotherRow() async throws {
        for isVote in [true, false] {
            let started = expectation(description: "received request")
            let pending = PendingEntryResponse()
            let model = model { _ in
                await pending.wait(started)
                return BrowserFetchResponse(data: Data(), statusCode: 200, headers: [:])
            }
            let page = EntryPageParser.parse(html: Self.page, currentUsername: nil)
            let entry = try XCTUnwrap(page.entries.first)
            model.entries = [entry]
            let task = Task {
                if isVote {
                    await model.vote(for: entry, rate: 1)
                } else {
                    await model.toggleFavorite(for: entry)
                }
            }
            await fulfillment(of: [started], timeout: 3)
            let replacement = Self.page.replacingOccurrences(of: "/entry/42", with: "/entry/99")
            model.entries = EntryPageParser.parse(html: replacement, currentUsername: nil).entries
            await pending.finish()
            await task.value
            XCTAssertEqual(model.entries.map(\.id), ["99"])
            XCTAssertEqual(model.entries.first?.voteState, Entry.VoteState.none)
            XCTAssertEqual(model.entries.first?.isFavorited, false)
            XCTAssertEqual(model.entries.first?.favoriteCount, 4)
        }
    }

    func testServerFailuresKeepExistingRowsAndExposeTheError() async throws {
        let model = model { _ in
            BrowserFetchResponse(data: Data(), statusCode: 500, headers: [:])
        }
        let entry = try XCTUnwrap(EntryPageParser.parse(html: Self.page, currentUsername: nil).entries.first)
        model.entries = [entry]
        await model.toggleFavorite(for: entry)
        await model.vote(for: entry, rate: -1)
        await model.deleteEntry(id: entry.id)
        await model.goToPage(2)
        await model.loadEntries()
        XCTAssertEqual(model.entries.map(\.id), [entry.id])
        XCTAssertEqual(model.entries.first?.favoriteCount, entry.favoriteCount)
        XCTAssertEqual(model.entries.first?.voteState, entry.voteState)
        XCTAssertFalse(model.isLoading)
        XCTAssertEqual(model.error, NetworkError.requestFailed(statusCode: 500).localizedDescription)
    }
}

private actor EntryRequests {
    private(set) var posts: [URLRequest] = []

    func record(_ request: URLRequest) {
        if request.httpMethod == "POST" { posts.append(request) }
    }
}

private actor PendingEntryResponse {
    private var response: CheckedContinuation<Void, Never>?

    func wait(_ started: XCTestExpectation) async {
        await withCheckedContinuation { continuation in
            response = continuation
            started.fulfill()
        }
    }

    func finish() {
        response?.resume()
        response = nil
    }
}
