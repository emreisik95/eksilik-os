import SwiftUI
import UIKit
import Vision
import XCTest

@testable import EksilikApp

@MainActor
final class SeylerRenderingTests: XCTestCase {
    func testStoryWithoutArtworkHasAnAvailablePlaceholderSymbol() {
        XCTAssertNotNil(UIImage(systemName: SeylerFeedView.placeholderSymbol))
    }

    func testFeaturedAndCompactCardsDisplayParsedHeadlinesInFeedOrder() async throws {
        let model = SeylerFeedViewModel(service: service())
        await model.loadStories()
        XCTAssertEqual(model.stories.map(\.title), ["Winter Garden", "Summer Market"])
        let text = try await screenText(SeylerFeedView(viewModel: model))
        let featured = try XCTUnwrap(text.first { $0.text.contains("winter garden") })
        let compact = try XCTUnwrap(text.first { $0.text.contains("summer market") })
        XCTAssertGreaterThan(featured.centerY, compact.centerY, "Vision coordinates start at the bottom")
        XCTAssertTrue(text.contains { $0.text.contains("culture") })
    }

    func testFetchedArticleRendersParsedHeadlineHeadingAndParagraph() async throws {
        let root = temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try XCTUnwrap(URL(string: "https://eksiseyler.com/winter-garden"))
        let model = SeylerArticleViewModel(
            url: url, service: service(), store: OfflineSeylerStore(rootURL: root))
        await model.loadArticle()
        XCTAssertNil(model.error)
        XCTAssertFalse(model.isSaved)
        let text = try await screenText(SeylerReaderView(viewModel: model))
        try assertInVisualOrder(["winter garden", "garden notes", "plant new seeds"], in: text)
    }

    func testSavedArticleRendersMetadataAndAllTextBlocksWithNetworkDisabled() async throws {
        let root = temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineSeylerStore(rootURL: root)
        let url = try XCTUnwrap(URL(string: "https://eksiseyler.com/archive"))
        let article = SeylerArticle(
            sourceURL: url, title: "Forest Archive", summary: "Field report", category: "Nature",
            date: "2026", readCount: "284", shareCount: nil, heroImageURL: nil, authors: [],
            blocks: [
                .heading("Cedar Grove"), .paragraph("Tall trees"), .quote("Quiet river"),
                .list(["Green leaves"]),
            ]
        )
        _ = try await store.saveArticle(article)
        let model = SeylerArticleViewModel(url: url, service: service(), store: store)
        await model.loadArticle()
        XCTAssertTrue(model.isSaved)
        let text = try await screenText(SeylerReaderView(viewModel: model))
        try assertInVisualOrder(
            ["forest archive", "field report", "cedar grove", "tall trees", "quiet river", "green leaves"],
            in: text)
        XCTAssertTrue(text.contains { $0.text.contains("nature") })
    }

    private typealias Line = (text: String, centerY: CGFloat)

    private func assertInVisualOrder(
        _ expected: [String], in lines: [Line], file: StaticString = #filePath, line: UInt = #line
    ) throws {
        var previous = CGFloat.greatestFiniteMagnitude
        for phrase in expected {
            let found = try XCTUnwrap(
                lines.first { $0.text.contains(phrase) }, "Missing \(phrase) in \(lines)", file: file,
                line: line)
            XCTAssertLessThan(found.centerY, previous, phrase, file: file, line: line)
            previous = found.centerY
        }
    }

    private func temporaryStore() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    private func service() -> SeylerService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [HostedStoryProtocol.self]
        let session = URLSession(configuration: config)
        addTeardownBlock { session.invalidateAndCancel() }
        return SeylerService(session: session)
    }

    private func screenText(_ content: some View) async throws -> [Line] {
        let suite = "SeylerRenderingTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let host = UIHostingController(
            rootView: NavigationStack { content }
                .environmentObject(ThemeManager())
                .environmentObject(UserPreferences(defaults: defaults))
        )
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        await Task.yield()
        host.view.layoutIfNeeded()

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: host.view.bounds, format: format).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        let cgImage = try XCTUnwrap(image.cgImage)
        let recognition = VNRecognizeTextRequest()
        recognition.recognitionLevel = .accurate
        recognition.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: cgImage).perform([recognition])
        return (recognition.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map {
                ($0.string.lowercased(), observation.boundingBox.midY)
            }
        }
    }
}

private final class HostedStoryProtocol: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return XCTFail("Missing URL") }
        let html: String
        switch url.path {
        case "", "/":
            html = ["Winter Garden", "Summer Market"].enumerated().map { index, title in
                """
                <div class='mashup-box'><div class='mashup-title'><a href='/story-\(index)'>\(title)</a></div>
                <span class='meta-category'>Culture</span></div>
                """
            }.joined()
        case "/winter-garden":
            html = """
                <div class='content-detail'><h1 class='content-title'>Winter Garden</h1><div class='mashup-components'>
                <div class='content-block'><div class='content-body'><h2>Garden Notes</h2><p>Plant new seeds</p></div>
                </div></div></div>
                """
        default:
            XCTFail("Unexpected request to \(url)")
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        else {
            return XCTFail("Invalid response fixture")
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(html.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
