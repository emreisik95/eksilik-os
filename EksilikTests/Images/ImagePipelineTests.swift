import XCTest
@testable import EksilikApp

final class ImagePipelineTests: XCTestCase {
    private func pipeline() -> ImagePipeline {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ImageFixtureTransport.self]
        let session = URLSession(configuration: config)
        addTeardownBlock { session.invalidateAndCancel() }
        return ImagePipeline(session: session)
    }

    func testParallelReadersAndSubsequentReadShareOneDecodedImage() async throws {
        let pipeline = pipeline()
        let url = try XCTUnwrap(URL(string: "https://seyler.ekstat.com/" + UUID().uuidString + ".png"))
        async let first = pipeline.image(for: url)
        async let second = pipeline.image(for: url)
        let (one, two) = try await (first, second)
        let cached = try await pipeline.image(for: url)
        XCTAssertTrue(one === two)
        XCTAssertTrue(two === cached)
        XCTAssertEqual(one.size, CGSize(width: 1, height: 1))
        XCTAssertEqual(ImageFixtureTransport.count(for: url), 1)
        ImageFixtureTransport.clear(url)
    }

    func testFailuresAreNotCachedAndRetryAfterBrokenImageSucceeds() async throws {
        let pipeline = pipeline()
        let url = try XCTUnwrap(URL(string: "https://images.example/" + UUID().uuidString + ".png"))
        defer { ImageFixtureTransport.clear(url) }
        for expected in [ImagePipelineError.invalidResponse, .invalidImage] {
            do {
                _ = try await pipeline.image(for: url)
                XCTFail("Expected " + expected.localizedDescription)
            } catch {
                XCTAssertEqual(error.localizedDescription, expected.localizedDescription)
            }
        }
        let image = try await pipeline.image(for: url)
        XCTAssertEqual(image.size, CGSize(width: 1, height: 1))
        XCTAssertEqual(ImageFixtureTransport.count(for: url), 3)
    }
}

private final class ImageFixtureTransport: URLProtocol {
    private static let lock = NSLock()
    private static var counts: [URL: Int] = [:]

    static func count(for url: URL) -> Int {
        lock.withLock { counts[url, default: 0] }
    }

    static func clear(_ url: URL) {
        _ = lock.withLock { counts.removeValue(forKey: url) }
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return XCTFail("Missing URL") }
        let attempt = Self.lock.withLock {
            Self.counts[url, default: 0] += 1
            return Self.counts[url, default: 0]
        }
        let needsRetry = url.host == "images.example"
        let referer = needsRetry ? "https://eksisozluk.com/" : "https://eksiseyler.com/"
        XCTAssertEqual(request.value(forHTTPHeaderField: "Referer"), referer)
        XCTAssertTrue(request.value(forHTTPHeaderField: "Accept")?.contains("image/webp") == true)
        let status = needsRetry && attempt == 1 ? 503 : 200
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            return XCTFail("Invalid HTTP fixture")
        }
        let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGNwAAAAQgBBKTf07wAAAABJRU5ErkJggg=="
        let data = needsRetry && attempt == 2 ? nil : Data(base64Encoded: png)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data ?? Data([0xff]))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
