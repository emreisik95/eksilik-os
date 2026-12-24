import XCTest
@testable import EksilikApp

final class SozlukImageTests: XCTestCase {
    private func cacheURL() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func page(_ code: String) -> String {
        #"<img id="image" src="//cdn.example.com/2026/\#(code).png">"#
    }

    func testOnlyPictureLinksCarryACode() throws {
        for (link, code) in [
            ("https://soz.lk/i/abc123", "abc123"), ("http://SOZ.LK/i/abc123/", "abc123"),
            ("https://eksisozluk.com/img/x9", "x9"), ("https://www.eksisozluk.com/img/x9?a=1", "x9"),
            ("https://soz.lk/abc123", nil), ("https://soz.lk/i/abc/more", nil), ("https://soz.lk/i/a-b", nil),
            ("https://example.com/i/abc123", nil), ("https://eksisozluk.com/entry/42", nil),
        ] as [(String, String?)] {
            XCTAssertEqual(SozlukImageLink.code(in: try XCTUnwrap(URL(string: link))), code, link)
            XCTAssertEqual(ImageURLNormalizer.isImageURL(link), code != nil, link)
        }
    }

    func testPictureAddressComesFromThePageAndNeverFromTheSitesOwnArtwork() {
        XCTAssertEqual(
            SozlukImageLink.imageURL(inPage: page("abc123"), code: "abc123")?.absoluteString,
            "https://cdn.example.com/2026/abc123.png"
        )
        let meta = #"<meta property="og:image" content="https://cdn.example.com/abc123.jpg">"#
        XCTAssertEqual(
            SozlukImageLink.imageURL(inPage: meta, code: "abc123")?.absoluteString,
            "https://cdn.example.com/abc123.jpg"
        )
        let removed = #"<meta property="og:image" content="https://cdn.example.com/logo.png">"#
        XCTAssertNil(SozlukImageLink.imageURL(inPage: removed, code: "abc123"))
        let itself = #"<img id="image" src="https://soz.lk/i/abc123">"#
        XCTAssertNil(SozlukImageLink.imageURL(inPage: itself, code: "abc123"))
    }

    func testAnAddressIsLookedUpOnceKeptAcrossLaunchesAndForgottenOnRequest() async throws {
        let site = SiteFixture(["/img/abc123": page("abc123")])
        let cache = cacheURL()
        let link = try XCTUnwrap(URL(string: "https://soz.lk/i/abc123"))
        let plain = try XCTUnwrap(URL(string: "https://cdn.example.com/a.png"))
        let resolver = SozlukImageResolver(client: client(for: site), cacheURL: cache)

        async let first = resolver.downloadURL(for: link)
        async let second = resolver.downloadURL(for: link)
        let (one, two) = try await (first, second)
        XCTAssertEqual(one.absoluteString, "https://cdn.example.com/2026/abc123.png")
        XCTAssertEqual(one, two)
        let unchanged = try await resolver.downloadURL(for: plain)
        XCTAssertEqual(unchanged, plain)

        let relaunched = SozlukImageResolver(client: client(for: site), cacheURL: cache)
        let cached = try await relaunched.downloadURL(for: link)
        XCTAssertEqual(cached, one)
        var fetched = await site.fetched
        XCTAssertEqual(fetched, ["/img/abc123"])

        await relaunched.forget(link)
        _ = try await relaunched.downloadURL(for: link)
        fetched = await site.fetched
        XCTAssertEqual(fetched.count, 2)
    }

    func testARemovedPictureFailsAndIsTriedAgain() async throws {
        let site = SiteFixture(["/img/abc123": "<h1>böyle bir görsel yok</h1>"])
        let link = try XCTUnwrap(URL(string: "https://soz.lk/i/abc123"))
        let resolver = SozlukImageResolver(client: client(for: site), cacheURL: cacheURL())
        do {
            _ = try await resolver.downloadURL(for: link)
            XCTFail("Expected a failure")
        } catch {
            XCTAssertEqual(error.localizedDescription, ImagePipelineError.invalidResponse.localizedDescription)
        }
        await site.set(page("abc123"), for: "/img/abc123")
        let resolved = try await resolver.downloadURL(for: link)
        XCTAssertEqual(resolved.absoluteString, "https://cdn.example.com/2026/abc123.png")
    }

    func testPipelineDownloadsThePictureBehindTheLink() async throws {
        let code = "p" + UUID().uuidString.prefix(8).lowercased()
        let site = SiteFixture(["/img/\(code)": page(code)])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PictureTransport.self]
        let session = URLSession(configuration: config)
        addTeardownBlock { session.invalidateAndCancel() }
        let pipeline = ImagePipeline(
            session: session,
            resolver: SozlukImageResolver(client: client(for: site), cacheURL: cacheURL())
        )
        let link = try XCTUnwrap(URL(string: "https://soz.lk/i/\(code)"))
        let image = try await pipeline.image(for: link)
        XCTAssertEqual(image.size, CGSize(width: 1, height: 1))
    }

    func testEntryPicturesIncludeTheSitesOwnLinks() {
        let html = """
            <h1 id="title" data-title="t" data-slug="t" data-id="1"></h1><ul id="entry-item-list">
            <li data-author="ay" data-author-id="3"><div class="content">bak
            <a class="url" href="https://soz.lk/i/abc123">görsel</a></div>
            <a class="entry-date permalink" href="/entry/42">bugün</a></li></ul>
            """
        let page = EntryPageParser.parse(html: html, currentUsername: nil)
        XCTAssertEqual(page.entries.first?.imageURLs, ["https://soz.lk/i/abc123"])
    }
}

/// Serves a picture only from the CDN address, so a request for the page fails.
private final class PictureTransport: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url, statusCode: url.host == "cdn.example.com" ? 200 : 404, httpVersion: nil, headerFields: nil
              ) else { return }
        let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGNwAAAAQgBBKTf07wAAAABJRU5ErkJggg=="
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(base64Encoded: png) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
