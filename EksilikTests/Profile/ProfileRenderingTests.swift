import Combine
import SwiftUI
import UIKit
import Vision
import XCTest
@testable import EksilikApp

@MainActor
final class ProfileRenderingTests: XCTestCase {
    private let header = """
        <h1 id="user-profile-title" data-nick="Amber Atlas"></h1>
        <p class="muted">Forest archivist</p><span id="entry-count-total">41</span>
        """
    private let entry = """
        <h1 id="title" data-title="Spring Garden" data-slug="spring--41"></h1>
        <ul id="entry-item-list"><li data-author="Amber Atlas" data-author-id="3" data-favorite-count="1">
        <div class="content">Maple river note</div>
        <a class="entry-date permalink" href="/entry/41">2020</a></li></ul>
        """

    func testParsedIdentityAndEntryAreVisibleInReadingOrder() async throws {
        let lines = try await render(entries: entry)
        let title = try XCTUnwrap(lines.first { $0.text.contains("amber atlas") }, "\(lines)")
        let bio = try XCTUnwrap(lines.first { $0.text.contains("forest archivist") }, "\(lines)")
        let topic = try XCTUnwrap(lines.first { $0.text.contains("spring garden") }, "\(lines)")
        let content = try XCTUnwrap(lines.first { $0.text.contains("maple river note") }, "\(lines)")
        XCTAssertGreaterThan(title.centerY, bio.centerY)
        XCTAssertGreaterThan(bio.centerY, topic.centerY)
        XCTAssertGreaterThan(topic.centerY, content.centerY)
    }

    func testWideProfileShowsAccountAndFilterControlsBesideItsEntryList() async throws {
        let lines = try await render(entries: entry, width: 1024)
        let bio = try XCTUnwrap(lines.first { $0.text.contains("forest archivist") }, "\(lines)")
        let images = try XCTUnwrap(lines.first { $0.text.contains("gorseller") }, "\(lines)")
        let stats = try XCTUnwrap(lines.first { $0.text.contains("istatistikler") }, "\(lines)")
        let entry = try XCTUnwrap(lines.first { $0.text.contains("maple river note") }, "\(lines)")
        XCTAssertLessThan(bio.centerX, entry.centerX)
        XCTAssertLessThan(images.centerX, entry.centerX)
        XCTAssertLessThan(stats.centerX, entry.centerX)
        XCTAssertGreaterThan(bio.centerY, images.centerY)
        XCTAssertGreaterThan(images.centerY, stats.centerY)
    }

    func testEmptyPageKeepsTheProfileHeaderAndShowsTheEmptyEntriesMessage() async throws {
        let lines = try await render(entries: "<ul id='entry-item-list'></ul>")
        let bio = try XCTUnwrap(lines.first { $0.text.contains("forest archivist") }, "\(lines)")
        let empty = try XCTUnwrap(lines.first { $0.text.contains("entry bulunamad") }, "\(lines)")
        XCTAssertGreaterThan(bio.centerY, empty.centerY)
        XCTAssertFalse(lines.contains { $0.text.contains("maple river note") })
    }

    func testFailedProfileRequestDisplaysErrorAndRetryControl() async throws {
        let lines = try await render(entries: "", profileStatus: 500)
        let failure = try XCTUnwrap(lines.first { $0.text.contains("500") }, "\(lines)")
        let retry = try XCTUnwrap(lines.first { $0.text.contains("tekrar dene") }, "\(lines)")
        XCTAssertGreaterThan(failure.centerY, retry.centerY)
        XCTAssertFalse(lines.contains { $0.text.contains("forest archivist") })
    }

    private struct Line: CustomStringConvertible {
        let text: String
        let centerX: CGFloat
        let centerY: CGFloat
        var description: String { text }
    }

    private func render(entries: String, profileStatus: Int = 200, width: CGFloat = 390) async throws -> [Line] {
        let profileHTML = header
        let transport = URLSession(configuration: .ephemeral)
        defer { transport.invalidateAndCancel() }
        let client = HTTPClient(session: transport, browserFetch: { request in
            switch request.url?.path {
            case "/biri/catalog-visitor":
                return BrowserFetchResponse(data: Data(profileHTML.utf8), statusCode: profileStatus, headers: [:])
            case "/son-entryleri":
                return BrowserFetchResponse(data: Data(entries.utf8), statusCode: 200, headers: [:])
            default:
                XCTFail("Unexpected request \(String(describing: request.url))")
                return BrowserFetchResponse(data: Data(), statusCode: 404, headers: [:])
            }
        })
        let model = UserProfileViewModel(
            username: "catalog-visitor", userService: UserService(client: client),
            entryService: EntryService(client: client)
        )
        let loaded = expectation(description: "ProfileView finished its initial request")
        let subscription = model.$isLoading.dropFirst().filter { !$0 }.prefix(1).sink { _ in loaded.fulfill() }
        defer { subscription.cancel() }
        let suite = "ProfileRenderingTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let host = UIHostingController(rootView: NavigationStack { ProfileView(viewModel: model) }
            .environmentObject(ThemeManager())
            .environmentObject(SessionManager.shared)
            .environmentObject(UserPreferences(defaults: defaults)))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 844)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        await fulfillment(of: [loaded], timeout: 5)
        let expected = profileStatus == 500 ? "tekrar dene" : "forest archivist"
        let limit = ContinuousClock.now.advanced(by: .seconds(5))
        var lines: [Line]
        repeat {
            await Task.yield()
            host.view.layoutIfNeeded()
            lines = try visibleText(in: host.view)
            if lines.contains(where: { $0.text.contains(expected) }) { return lines }
            try await Task.sleep(for: .milliseconds(50))
        } while ContinuousClock.now < limit
        return lines
    }

    private func visibleText(in view: UIView) throws -> [Line] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Rendered profile"
        add(attachment)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: XCTUnwrap(image.cgImage)).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let normalized = text.lowercased().folding(options: .diacriticInsensitive, locale: .current)
                .replacingOccurrences(of: "ı", with: "i")
            return Line(text: normalized, centerX: observation.boundingBox.midX, centerY: observation.boundingBox.midY)
        }.sorted { $0.centerY > $1.centerY }
    }
}
