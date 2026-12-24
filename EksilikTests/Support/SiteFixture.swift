import XCTest
@testable import EksilikApp

/// The site as a table of pages, keyed by path and query. Anything else is a 404.
actor SiteFixture {
    private(set) var requests: [URLRequest] = []
    private var pages: [String: String]
    /// What a post answers with; by default an empty success.
    private var postBody: String

    init(_ pages: [String: String] = [:], postBody: String = "") {
        self.pages = pages
        self.postBody = postBody
    }

    var fetched: [String] { requests.map(Self.key) }

    func set(_ body: String, for key: String) { pages[key] = body }

    func respond(to request: URLRequest) -> BrowserFetchResponse {
        requests.append(request)
        let body = request.httpMethod == "POST" ? postBody : pages[Self.key(request)]
        return BrowserFetchResponse(data: Data((body ?? "").utf8), statusCode: body == nil ? 404 : 200, headers: [:])
    }

    private static func key(_ request: URLRequest) -> String {
        guard let url = request.url else { return "" }
        return url.path + (url.query.map { "?" + $0 } ?? "")
    }
}

extension XCTestCase {
    func client(for site: SiteFixture) -> HTTPClient {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return HTTPClient(session: session) { await site.respond(to: $0) }
    }

    func temporaryDefaults() throws -> UserDefaults {
        let suite = "EksilikTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }
}
