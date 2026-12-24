import XCTest
@testable import EksilikApp

@MainActor
final class SearchFeatureTests: XCTestCase {
    private func model(fetch: @escaping HTTPClient.BrowserFetch) -> SearchViewModel {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return SearchViewModel(client: HTTPClient(session: session, browserFetch: fetch))
    }

    private func search(_ text: String, model: SearchViewModel) async {
        model.query = text
        await model.search()?.value
    }

    func testSuggestionsNormalizeTheQueryAndRecoverFromErrors() async {
        let model = model { request in
            let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems
            let query = items?.first(where: { $0.name == "q" })?.value
            let status = query == "hata" ? 500 : 200
            let json = query == "boş" ? "{}" : #"{"Titles":["örnek"],"Nicks":["ay"]}"#
            return BrowserFetchResponse(data: Data(json.utf8), statusCode: status, headers: [:])
        }
        await search("  hata ", model: model)
        XCTAssertEqual(model.presentationState, .failure)
        await search("boş", model: model)
        XCTAssertEqual(model.presentationState, .empty)
        await search("  örn ", model: model)
        XCTAssertEqual(model.presentationState, .results)
        XCTAssertEqual(model.titles, ["örnek"])
        XCTAssertEqual(model.nicks, ["ay"])
        model.query = "a"
        model.search()
        XCTAssertEqual(model.presentationState, .needsMoreCharacters)
        XCTAssertTrue(model.titles.isEmpty && model.nicks.isEmpty)
        XCTAssertNil(model.searchError)
        model.query = ""
        model.search()
        XCTAssertEqual(model.presentationState, .discovery)
    }

    func testCancelledSearchCannotOverwriteANewerQuery() async {
        let firstStarted = expectation(description: "old search started")
        let gate = SearchGate()
        let model = model { request in
            let old = request.url?.query?.contains("eski") == true
            if old {
                await gate.wait(firstStarted)
            }
            let name = old ? "eski" : "yeni"
            let data = Data("{\"Titles\":[\"\(name)\"]}".utf8)
            return BrowserFetchResponse(data: data, statusCode: 200, headers: [:])
        }
        model.query = "eski"
        let old = model.search()
        await fulfillment(of: [firstStarted], timeout: 3)
        XCTAssertEqual(model.presentationState, .loading)
        await search("yeni", model: model)
        await gate.resume()
        await old?.value
        XCTAssertEqual(model.titles, ["yeni"])
        XCTAssertEqual(model.presentationState, .results)
    }

    func testChannelsParseAndRemainFollowedOnWriteFailure() async throws {
        let html = """
            <ul id="channel-follow-list"><li>ignored</li>
            <li><h3><a class="index-link" href="/basliklar/m/kanal/yasam">#yaşam</a></h3>
            <p>günlük</p><button class="channel-button" data-followed="false"></button></li></ul>
            """
        let model = model { request in
            let failed = request.url?.path == "/kanal/takip-birak"
            return BrowserFetchResponse(data: Data(html.utf8), statusCode: failed ? 500 : 200, headers: [:])
        }
        await model.loadChannels()
        let channel = try XCTUnwrap(model.channels.first)
        XCTAssertEqual(channel.id, "yasam")
        XCTAssertEqual(channel.description, "günlük")
        XCTAssertEqual(channel.link, "basliklar/kanal/yasam")
        await model.toggleFollow(channel: channel)
        XCTAssertEqual(model.channels.first?.isFollowed, true)
        await model.toggleFollow(channel: channel)
        XCTAssertEqual(model.channels.first?.isFollowed, true)
        await model.loadChannels()
        XCTAssertFalse(model.isLoadingChannels)
        let unavailable = self.model { _ in BrowserFetchResponse(data: Data(), statusCode: 500, headers: [:]) }
        await unavailable.loadChannels()
        XCTAssertNotNil(unavailable.channelError)
        XCTAssertTrue(unavailable.channels.isEmpty)
    }
}

private actor SearchGate {
    private var pending: CheckedContinuation<Void, Never>?

    func wait(_ started: XCTestExpectation) async {
        await withCheckedContinuation { continuation in
            pending = continuation
            started.fulfill()
        }
    }

    func resume() {
        pending?.resume()
        pending = nil
    }
}
