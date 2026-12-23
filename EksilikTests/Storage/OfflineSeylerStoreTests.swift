import XCTest
@testable import EksilikApp

final class OfflineSeylerStoreTests: XCTestCase {
    private var rootURL: URL!
    private var store: OfflineSeylerStore!

    override func setUp() {
        super.setUp()
        rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("offline-seyler-tests-\(UUID().uuidString)", isDirectory: true)
        store = OfflineSeylerStore(rootURL: rootURL)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: rootURL)
        store = nil
        rootURL = nil
        super.tearDown()
    }

    func testArticleRoundTripsAndRepeatedSaveReplacesOneStableItem() async throws {
        let article = makeArticle(title: "ilk başlık")
        let first = try await store.saveArticle(article)
        let second = try await store.saveArticle(makeArticle(title: "güncel başlık"))
        let loaded = try await store.loadArticle(sourceURL: article.sourceURL)
        let listed = try await store.listArticles()

        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(loaded.article.title, "güncel başlık")
        XCTAssertEqual(listed.count, 1)
        XCTAssertEqual(listed.first?.article.blocks, article.blocks)
    }

    func testMediaLookupAndDeleteAreScopedToTheSavedArticle() async throws {
        let article = makeArticle(title: "çevrimdışı")
        let saved = try await store.saveArticle(article)
        let imageURL = try XCTUnwrap(article.heroImageURL)

        let localURL = try await store.saveMedia(
            Data("image".utf8),
            articleID: saved.id,
            sourceURL: imageURL
        )
        let resolvedURL = await store.localMediaURL(
            articleID: saved.id,
            sourceURL: imageURL
        )

        XCTAssertEqual(resolvedURL, localURL)

        try await store.deleteArticle(id: saved.id)
        let remaining = try await store.listArticles()
        let deletedMediaURL = await store.localMediaURL(
            articleID: saved.id,
            sourceURL: imageURL
        )
        XCTAssertTrue(remaining.isEmpty)
        XCTAssertNil(deletedMediaURL)
    }

    func testUnavailableHeroDoesNotPreventOfflineReadingOrLaterImageDownloads() async throws {
        let inlineImage = try XCTUnwrap(URL(string: "https://media.invalid/inline.jpg"))
        let article = makeArticle(title: "çevrimdışı", extraBlocks: [.image(url: inlineImage, caption: "görsel")])
        let heroImage = try XCTUnwrap(article.heroImageURL)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ArticleImageFixture.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let saved = try await store.saveArticleAndMedia(article, session: session)

        let reopened = OfflineSeylerStore(rootURL: rootURL)
        let loaded = try await reopened.loadArticle(sourceURL: article.sourceURL)
        let unavailable = await reopened.localMediaURL(articleID: saved.id, sourceURL: heroImage)
        let available = await reopened.localMediaURL(articleID: saved.id, sourceURL: inlineImage)
        XCTAssertEqual(loaded.article, article)
        XCTAssertNil(unavailable)
        let localImage = try XCTUnwrap(available)
        XCTAssertEqual(try Data(contentsOf: localImage), ArticleImageFixture.imageBytes)
    }

    private func makeArticle(title: String, extraBlocks: [SeylerArticleBlock] = []) -> SeylerArticle {
        SeylerArticle(
            sourceURL: URL(string: "https://eksiseyler.com/ornek-yazi")!,
            title: title,
            summary: "özet",
            category: "bilim",
            date: "14.08.2026",
            readCount: "42",
            shareCount: nil,
            heroImageURL: URL(string: "https://media.invalid/hero.jpg"),
            authors: ["yazar"],
            blocks: [
                .paragraph("ilk paragraf"),
                .heading("ara başlık"),
                .list(["bir", "iki"]),
            ] + extraBlocks
        )
    }
}

private final class ArticleImageFixture: URLProtocol {
    static let imageBytes = Data([0xff, 0xd8, 0xff, 0xd9])

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let found = url.path == "/inline.jpg"
        guard let response = HTTPURLResponse(
            url: url, statusCode: found ? 200 : 503, httpVersion: "HTTP/1.1", headerFields: nil
        ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: found ? Self.imageBytes : Data("unavailable".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
