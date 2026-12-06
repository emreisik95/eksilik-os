import XCTest
@testable import EksilikApp

final class ReaderServiceContractTests: XCTestCase {
    private func client(_ fetch: @escaping @Sendable (URLRequest) -> BrowserFetchResponse) -> HTTPClient {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return HTTPClient(session: session, browserFetch: { fetch($0) })
    }

    func testPublicFeedConvenienceMethodsRequestTheSelectedPageAndApplyTheBlockRule() async throws {
        let api = TopicService(client: client { request in
            let path = request.url?.path
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertTrue(["/basliklar/gundem", "/basliklar/bugun/3"].contains(path ?? ""))
            let title = path == "/basliklar/gundem" ? "orchard" : "garden"
            let html = """
                <ul class="topic-list partial mobile"><li><a href="/\(title)--42">\(title)<small>1</small></a></li>
                <li><a href="/hidden--9">hidden<small>3</small></a></li></ul>
                """
            return BrowserFetchResponse(data: Data(html.utf8), statusCode: 200, headers: [:])
        })
        let popular = try await api.fetchPopularTopics(isBlocked: { $0 == "hidden" })
        let today = try await api.fetchTodayTopics(page: 3, isBlocked: { $0 == "hidden" })
        XCTAssertEqual(popular.map(\.title), ["orchard"])
        XCTAssertEqual(today.map(\.title), ["garden"])
        XCTAssertEqual(popular.map(\.entryCount), ["1"])
    }

    func testBlockRequestSendsTheAuthorAsFormDataAndPropagatesARejectedWrite() async throws {
        let api = EntryService(client: client { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/userrelation/addrelation")
            XCTAssertEqual(
                request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded; charset=utf-8"
            )
            XCTAssertEqual(request.httpBody.flatMap { String(data: $0, encoding: .utf8) }, "Id=7%268&r=m")
            return BrowserFetchResponse(data: Data(), statusCode: 422, headers: [:])
        })
        do {
            try await api.blockUser(authorId: "7&8")
            XCTFail("Expected the rejected relationship change to reach the caller")
        } catch NetworkError.requestFailed(let status) {
            XCTAssertEqual(status, 422)
        }
    }

    func testProfileActionKeepsTheServerProvidedQueryAndReportsAMissingResource() async throws {
        let api = UserService(client: client { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/relation/read")
            XCTAssertEqual(request.url?.query, "nick=amber%20finch")
            return BrowserFetchResponse(data: Data(), statusCode: 404, headers: [:])
        })
        do {
            try await api.performAction(url: "relation/read?nick=amber%20finch")
            XCTFail("Expected a missing profile action")
        } catch NetworkError.notFound {}
    }

    func testSearchLeavesMalformedSuggestionsEmptyButDoesNotHideRateLimiting() async throws {
        let api = SearchService(client: client { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/autocomplete/query")
            let components = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
            let query = components?.queryItems?.first { $0.name == "q" }?.value
            XCTAssertTrue(["river & reed", "again"].contains(query ?? ""))
            let status = query == "again" ? 429 : 200
            return BrowserFetchResponse(data: Data("[1,2]".utf8), statusCode: status, headers: [:])
        })
        let empty = try await api.search(query: "river & reed")
        XCTAssertTrue(empty.titles.isEmpty && empty.nicks.isEmpty)
        do {
            _ = try await api.search(query: "again")
            XCTFail("Expected rate limiting to reach the search screen")
        } catch NetworkError.rateLimited {}
    }
}
