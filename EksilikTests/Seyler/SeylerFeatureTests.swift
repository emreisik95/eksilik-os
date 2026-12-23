import XCTest
@testable import EksilikApp

@MainActor
final class SeylerFeatureTests: XCTestCase {
    private func service(_ transport: URLProtocol.Type = StoryFixtures.self) -> SeylerService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [transport]
        let session = URLSession(configuration: config)
        addTeardownBlock { session.invalidateAndCancel() }
        return SeylerService(session: session)
    }

    func testCategoryChangeReplacesFeedAndErrorClearsAfterRetry() async {
        let model = SeylerFeedViewModel(service: service())
        model.selectedCategory = .science
        await model.loadStories()
        XCTAssertEqual(model.stories.map(\.title), ["Bilim"])
        model.selectedCategory = .news
        await model.loadStories()
        XCTAssertEqual(model.error, NetworkError.requestFailed(statusCode: 503).localizedDescription)
        XCTAssertFalse(model.isLoading)
        model.selectedCategory = .culture
        await model.loadStories()
        XCTAssertEqual(model.stories.map(\.title), ["Kültür"])
        XCTAssertNil(model.error)
    }

    func testArticleSavedThenReopenedOfflineCanBeRemovedAndFailsToReload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try XCTUnwrap(URL(string: "https://eksiseyler.com/kisa-yazi"))
        let store = OfflineSeylerStore(rootURL: root)
        let model = SeylerArticleViewModel(url: url, service: service(), store: store)
        await model.saveForOffline()
        XCTAssertFalse(model.isSaved)
        await model.loadArticle()
        let article = try XCTUnwrap(model.article)
        XCTAssertEqual(article.title, "Kısa yazı")
        XCTAssertEqual(model.galleryURLs(for: article), [])
        XCTAssertEqual(model.displayURL(for: url), url)
        await model.saveForOffline()
        XCTAssertTrue(model.isSaved)
        XCTAssertFalse(model.isSaving)
        await model.loadArticle(force: true)
        XCTAssertNil(model.error)
        let reader = SeylerArticleViewModel(url: url, service: service(OfflineConnection.self), store: store)
        await reader.loadArticle(force: true)
        XCTAssertTrue(reader.isSaved)
        XCTAssertEqual(reader.article?.title, article.title)
        XCTAssertNil(reader.error)
        await reader.removeOfflineCopy()
        XCTAssertFalse(reader.isSaved)
        let fresh = SeylerArticleViewModel(url: url, service: service(OfflineConnection.self), store: store)
        await fresh.loadArticle()
        XCTAssertNil(fresh.article)
        XCTAssertNotNil(fresh.error)
        XCTAssertFalse(fresh.isLoading)
    }

    func testArticleRejectsForeignHostAndMalformedResponses() async throws {
        let service = service()
        let urls = [
            "https://others.example/story", "https://eksiseyler.com/bad-html", "https://eksiseyler.com/bad-utf8",
        ]
        for path in urls {
            let url = try XCTUnwrap(URL(string: path))
            do {
                _ = try await service.fetchArticle(url: url)
                XCTFail("Unexpected article for " + path)
            } catch {
                let expected: NetworkError = url.host == "others.example" ? .invalidURL : .decodingFailed
                XCTAssertEqual(error.localizedDescription, expected.localizedDescription)
            }
        }
    }
}

private final class OfflineConnection: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

private final class StoryFixtures: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return XCTFail("Missing URL") }
        XCTAssertEqual(url.host, "eksiseyler.com")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept-Language"), "tr-TR,tr;q=0.9")
        let (status, data) = response(for: url.path)
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            return XCTFail("Invalid HTTP fixture")
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    private func response(for path: String) -> (Int, Data) {
        switch path {
        case "/kategori/bilim", "/kategori/kultur":
            let title = path.hasSuffix("bilim") ? "Bilim" : "Kültür"
            let html = "<div class='mashup-box'><div class='mashup-title'><a href='/konu'>\(title)</a></div></div>"
            return (200, Data(html.utf8))
        case "/kategori/haber": return (503, Data())
        case "/kisa-yazi":
            return (200, Data("""
                <div class="content-detail"><h1 class="content-title">Kısa yazı</h1><div class="mashup-components">
                <div class="content-block"><div class="content-body"><p>İlk bölüm.</p></div></div></div></div>
                """.utf8))
        case "/bad-utf8": return (200, Data([0xff]))
        case "/bad-html": return (200, Data("<html></html>".utf8))
        default: return (404, Data())
        }
    }

    override func stopLoading() {}
}
