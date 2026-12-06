import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class OfflineScreenInteractionTests: XCTestCase {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
        try super.tearDownWithError()
    }

    func testSavedImageLinkShowsItsOwnLocalFileAndMissingLinkKeepsTheReaderOpen() async throws {
        let store = OfflineTopicStore(rootURL: directory)
        let topic = makeTopic("Garden archive")
        let images = ["red", "missing", "green"].map { "https://media.example.test/\($0).png" }
        let html = zip(["Red", "Missing", "Green"], images).map { "<a href='\($1)'>\($0)</a>" }.joined(separator: " ")
        try await seed(topic, html: html, images: images, store: store)
        for (url, color) in [(images[0], UIColor.red), (images[2], UIColor.green)] {
            let path = try await store.mediaDestinationURL(topicID: topic.id, sourceURL: url)
            let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40))
            try image.pngData { context in
                color.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            }.write(to: path)
        }
        let window = try reader(topic, store: store)
        let body = try await entryBody(in: window, contains: "Green")
        try activate("Missing", in: body)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertNil(window.rootViewController?.presentedViewController)
        try activate("Green", in: body)
        try await waitFor { window.rootViewController?.presentedViewController?.view.window === window }
        var pixel: [UInt8] = []
        let limit = ContinuousClock.now.advanced(by: .seconds(5))
        while ContinuousClock.now < limit {
            window.layoutIfNeeded()
            pixel = try fixtureCenterPixel(in: window)
            if pixel[1] > 220 && pixel[0] < 35 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        if pixel.count != 4 || pixel[1] <= 220 || pixel[0] >= 35 {
            let capture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            add(XCTAttachment(image: capture))
            XCTFail("Expected the second cached file (green), received \(pixel)")
        }
    }

    func testShowingHiddenReadEntriesRestoresVisibleBodyAndPersistsThePreference() async throws {
        let store = OfflineTopicStore(rootURL: directory)
        let topic = makeTopic("Garden archive")
        try await seed(topic, html: "Cedar journal", images: [], store: store)
        _ = try await store.setEntryRead(topicID: topic.id, entryID: "7", isRead: true)
        _ = try await store.setHidesReadEntries(topicID: topic.id, hides: true)
        let window = try reader(topic, store: store)
        try await waitFor { self.revealButton(in: window) != nil }
        let text = try await fixtureScreenText(window).map(\.text).joined(separator: " ")
        XCTAssertTrue(text.contains("entry kalmadi"), text)
        XCTAssertFalse(text.contains("cedar journal"), text)
        let reveal = try XCTUnwrap(revealButton(in: window))
        reveal.sendActions(for: .touchUpInside)
        _ = try await entryBody(in: window, contains: "Cedar journal")
        let state = try await OfflineTopicStore(rootURL: directory).loadReadState(topicID: topic.id)
        XCTAssertFalse(state.hidesReadEntries)
        XCTAssertTrue(state.isRead("7"))
    }

    func testLibraryReloadsMixedDownloadsOnNotificationAndRendersDeletionAndEmptyStates() async throws {
        let store = OfflineTopicStore(rootURL: directory.appendingPathComponent("topics"))
        let articles = OfflineSeylerStore(rootURL: directory.appendingPathComponent("stories"))
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let manager = OfflineDownloadManager(
            store: store, firstPage: { _ in throw URLError(.notConnectedToInternet) },
            sessionFactory: { _, _ in session })
        let model = OfflineLibraryViewModel(store: store, seylerStore: articles, manager: manager)
        let window = try hostFixtureScreen(OfflineLibraryView(viewModel: model), width: 390)
        let failed = makeTopic("Winter market")
        let queued = makeTopic("Summer market")
        try await store.saveTopic(queued)
        try await store.saveTopic(failed)
        try await store.updateStatus(id: failed.id, status: .failed, errorMessage: "Fixture storage full")
        let article = SeylerArticle(
            sourceURL: try XCTUnwrap(URL(string: "https://example.test/cedar")), title: "Cedar grove", summary: nil,
            category: "Plants", date: nil, readCount: nil, shareCount: nil, heroImageURL: nil, authors: [], blocks: [])
        _ = try await articles.saveArticle(article)
        NotificationCenter.default.post(name: .offlineSeylerDidChange, object: nil)
        try await waitFor {
            model.items.count == 2 && model.seylerItems.count == 1 && !model.isLoading
                && model.items.contains { $0.topic.id == failed.id && $0.topic.status == .failed }
        }
        let labels = ["winter market", "summer market", "fixture storage full", "cedar grove", "plants"]
        _ = try await rendered(window, containing: labels)
        let story = try XCTUnwrap(model.seylerItems.first)
        await model.delete(story)
        await model.cancel(queued)
        try await waitFor {
            model.seylerItems.isEmpty
                && model.items.contains { $0.topic.id == queued.id && $0.topic.status == .cancelled }
        }
        let partial = try await rendered(window, containing: ["iptal edildi", "winter market"])
        XCTAssertFalse(partial.contains("cedar grove"), partial)
        try await store.deleteTopic(id: failed.id)
        try await store.deleteTopic(id: queued.id)
        NotificationCenter.default.post(name: .offlineTopicsDidChange, object: nil)
        try await waitFor { model.items.isEmpty && !model.isLoading }
        let empty = try await rendered(window, containing: ["icerik yok"])
        XCTAssertFalse(empty.contains("market"), empty)
    }

    private func rendered(_ window: UIWindow, containing labels: [String]) async throws -> String {
        let limit = ContinuousClock.now.advanced(by: .seconds(5))
        var visible: String
        repeat {
            visible = try await fixtureScreenText(window).map(\.text).joined(separator: " ")
            if labels.allSatisfy(visible.contains) { return visible }
            try await Task.sleep(for: .milliseconds(50))
        } while ContinuousClock.now < limit
        XCTFail("Expected \(labels) on the library screen. Observed \(visible)")
        return visible
    }

    private func reader(_ topic: OfflineTopic, store: OfflineTopicStore) throws -> UIWindow {
        let key = "OfflineScreenInteractionTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defaults.set(true, forKey: "hasSeenOfflineReadSwipeOnboarding")
        addTeardownBlock { defaults.removePersistentDomain(forName: key) }
        let content = OfflineTopicView(topicID: topic.id, title: topic.title, store: store)
            .defaultAppStorage(defaults)
            .buttonStyle(HostedSelectionStyle())
        return try hostFixtureScreen(content, width: 390)
    }

    private func activate(_ label: String, in body: UITextView) throws {
        let range = (body.attributedText.string as NSString).range(of: label)
        XCTAssertNotEqual(range.location, NSNotFound)
        let link = try XCTUnwrap(body.attributedText.attribute(.link, at: range.location, effectiveRange: nil) as? URL)
        let handler = try XCTUnwrap(body.delegate as? EntryTextView.Coordinator)
        XCTAssertFalse(handler.textView(body, shouldInteractWith: link, in: range, interaction: .invokeDefaultAction))
    }

    private func entryBody(in window: UIWindow, contains text: String) async throws -> UITextView {
        var found: UITextView?
        try await waitFor {
            found = self.views(UITextView.self, in: window).first { $0.text.contains(text) }
            return found != nil
        }
        return try XCTUnwrap(found)
    }

    private func revealButton(in window: UIWindow) -> HostedSelectionButton? {
        views(HostedSelectionButton.self, in: window).first {
            let frame = $0.convert($0.bounds, to: window)
            return frame.midY > window.bounds.height * 0.3 && frame.midY < window.bounds.height * 0.8
        }
    }

    private func views<V: UIView>(_ kind: V.Type, in view: UIView) -> [V] {
        ((view as? V).map { [$0] } ?? []) + view.subviews.flatMap { views(kind, in: $0) }
    }

    private func waitFor(_ ready: () -> Bool) async throws {
        let limit = ContinuousClock.now.advanced(by: .seconds(5))
        while ContinuousClock.now < limit {
            if ready() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw URLError(.timedOut)
    }

    private func makeTopic(_ title: String) -> OfflineTopic {
        OfflineTopic(title: title, request: TopicRequest(link: "/" + UUID().uuidString + "--2"), contentMode: .normal,
                     pageLimit: .fivePages, totalPages: 1)
    }

    private func seed(_ topic: OfflineTopic, html: String, images: [String], store: OfflineTopicStore) async throws {
        try await store.saveTopic(topic)
        let entry = OfflineEntry(id: "7", contentHTML: html, authorNick: "Sky", authorID: "4", authorAvatarURL: nil,
                                 date: "March", favoriteCount: 0, imageURLs: images)
        let page = OfflineTopicPage(topicID: topic.id, pageNumber: 1, title: topic.title, entries: [entry])
        try await store.savePage(page)
    }
}
