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

    func testSavedReaderDisplaysTheLocalPhotoCaptionAndBylineWhenAnotherPhotoIsCorrupt() async throws {
        let root = temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineSeylerStore(rootURL: root)
        let source = try XCTUnwrap(URL(string: "https://eksiseyler.com/field-notes"))
        let hero = try XCTUnwrap(URL(string: "https://media.invalid/field.png"))
        let damaged = try XCTUnwrap(URL(string: "https://media.invalid/broken.png"))
        let article = SeylerArticle(
            sourceURL: source, title: "Field Notes", summary: nil, category: nil, date: nil,
            readCount: nil, shareCount: nil, heroImageURL: hero, authors: ["Cedar Finch"],
            blocks: [.image(url: damaged, caption: "Broken plate")]
        )
        let saved = try await store.saveArticle(article)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 260, height: 58)).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 260, height: 58))
            ("RIVER MAP" as NSString).draw(at: CGPoint(x: 16, y: 8), withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: 31), .foregroundColor: UIColor.black,
            ])
        }
        let localHero = try await store.saveMedia(image, articleID: saved.id, sourceURL: hero)
        let localBroken = try await store.saveMedia(Data("broken image".utf8), articleID: saved.id, sourceURL: damaged)
        let model = SeylerArticleViewModel(url: source, service: service(), store: store)
        await model.loadArticle()
        XCTAssertEqual(model.galleryURLs(for: article), [localHero, localBroken])
        let window = try hostFixtureScreen(SeylerReaderView(viewModel: model), width: 390)
        let lines = try await fixtureScreenText(window)
        let map = try XCTUnwrap(lines.first { $0.text.contains("river map") }, "\(lines)")
        let caption = try XCTUnwrap(lines.first { $0.text.contains("broken plate") }, "\(lines)")
        let byline = try XCTUnwrap(lines.first { $0.text.contains("cedar finch") }, "\(lines)")
        XCTAssertGreaterThan(map.box.midY, caption.box.midY)
        XCTAssertGreaterThan(caption.box.midY, byline.box.midY)
    }

    func testReaderToolbarSavesAndDeletesTheDisplayedArticleFromDisk() async throws {
        let root = temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineSeylerStore(rootURL: root)
        let url = try XCTUnwrap(URL(string: "https://eksiseyler.com/winter-garden"))
        let model = SeylerArticleViewModel(url: url, service: service(), store: store)
        await model.loadArticle()
        let article = try XCTUnwrap(model.article)
        let window = try hostFixtureScreen(
            SeylerReaderView(viewModel: model).buttonStyle(HostedSelectionStyle()), width: 390
        )
        for saved in [true, false] {
            try await activateOfflineButton(in: window, model: model, saved: saved)
            XCTAssertEqual(model.article, article)
            let stored = await store.contains(sourceURL: url)
            XCTAssertEqual(stored, saved)
            if saved {
                let roundTrip = try await OfflineSeylerStore(rootURL: root).loadArticle(sourceURL: url)
                XCTAssertEqual(roundTrip.article, article)
            }
        }
    }

    private func activateOfflineButton(in window: UIWindow, model: SeylerArticleViewModel, saved: Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(4)
        while ContinuousClock.now < deadline {
            window.layoutIfNeeded()
            let controls = descendants(of: window).compactMap { $0 as? HostedSelectionButton }
            // The download action precedes Share in the reader's trailing toolbar group.
            if controls.count == 2 {
                let ordered = controls.sorted {
                    $0.convert($0.bounds, to: window).midX < $1.convert($1.bounds, to: window).midX
                }
                let download = window.effectiveUserInterfaceLayoutDirection == .rightToLeft ? ordered[1] : ordered[0]
                download.sendActions(for: .touchUpInside)
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        while model.isSaved != saved, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(model.isSaved, saved, "Download toolbar action")
    }

    private func descendants(of view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap { descendants(of: $0) }
    }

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
