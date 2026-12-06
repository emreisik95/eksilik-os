import SwiftUI
import XCTest
@testable import EksilikApp

@MainActor
final class OfflineReaderLayoutTests: XCTestCase {
    func testEveryOfflineLayoutShowsOnlyTheUnreadEntryAndPreservesItsLink() async throws {
        let suite = "OfflineReaderLayoutTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "hasSeenOfflineReadSwipeOnboarding")
        let preferences = UserPreferences(defaults: defaults)
        let store = OfflineTopicStore.shared
        let topic = try await seed(store: store)
        addTeardownBlock { try await store.deleteTopic(id: topic.id) }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        for style in EntryLayoutStyle.allCases {
            preferences.entryLayoutStyle = style
            let reader = OfflineTopicView(topicID: topic.id, title: topic.title)
                .environmentObject(preferences)
                .environmentObject(ThemeManager())
                .defaultAppStorage(defaults)
            let host = UIHostingController(rootView: reader)
            window.rootViewController = host
            window.isHidden = false
            var displayed: UITextView?
            for _ in 0..<100 {
                host.view.layoutIfNeeded()
                displayed = textViews(in: host.view).first { $0.text.contains("kaynak") }
                if displayed != nil { break }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            let text = try XCTUnwrap(displayed, style.name)
            XCTAssertTrue(text.text.contains("okunmamış içerik"), style.name)
            XCTAssertGreaterThan(text.bounds.height, 0, style.name)
            let range = (text.text as NSString).range(of: "kaynak")
            let link = text.attributedText.attribute(.link, at: range.location, effectiveRange: nil) as? URL
            XCTAssertEqual(link?.host, "example.test", style.name)
            XCTAssertFalse(textViews(in: host.view).contains { $0.text.contains("gizli kayıt") }, style.name)
        }
    }

    private func textViews(in view: UIView) -> [UITextView] {
        if let text = view as? UITextView { return [text] }
        return view.subviews.flatMap(textViews)
    }

    private func seed(store: OfflineTopicStore) async throws -> OfflineTopic {
        let topic = OfflineTopic(
            title: "arşiv", request: TopicRequest(link: "/test-" + UUID().uuidString + "--2"), contentMode: .normal,
            pageLimit: .fivePages, totalPages: 1
        )
        try await store.saveTopic(topic)
        let contents = ["gizli kayıt", "okunmamış içerik <a href='https://example.test/bilgi'>kaynak</a>"]
        let entries = contents.enumerated().map { index, html in
            OfflineEntry(
                id: String(index), contentHTML: html, authorNick: "gece", authorID: "3", authorAvatarURL: nil,
                date: "01.01.2026", favoriteCount: 4, imageURLs: []
            )
        }
        let page = OfflineTopicPage(topicID: topic.id, pageNumber: 1, title: topic.title, entries: entries)
        try await store.savePage(page)
        _ = try await store.setEntryRead(topicID: topic.id, entryID: "0", isRead: true)
        _ = try await store.setHidesReadEntries(topicID: topic.id, hides: true)
        return topic
    }
}
