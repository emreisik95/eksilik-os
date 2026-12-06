import XCTest
@testable import EksilikApp

@MainActor
final class OfflineTopicReaderTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) {
            try FileManager.default.removeItem(at: root)
        }
        try super.tearDownWithError()
    }

    private func preferences() throws -> UserPreferences {
        let id = "OfflineTopicReaderTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        addTeardownBlock { defaults.removePersistentDomain(forName: id) }
        return UserPreferences(defaults: defaults)
    }

    func testReaderRendersSavedPagesAndRestoresHiddenEntriesAndLocalMedia() async throws {
        let store = OfflineTopicStore(rootURL: root)
        let image = "https://example.test/a.jpg"
        let topic = OfflineTopic(
            title: "gece", request: TopicRequest(link: "/gece--1"), contentMode: .normal,
            pageLimit: .fivePages, totalPages: 2
        )
        let first = OfflineEntry(
            id: "42", contentHTML: "<strong>ilk entry</strong>", authorNick: "ay", authorID: "1",
            authorAvatarURL: image, date: "d", favoriteCount: 0, imageURLs: [image, "missing"]
        )
        let second = OfflineEntry(
            id: "43", contentHTML: "ikinci", authorNick: "gün", authorID: "2",
            authorAvatarURL: nil, date: "d", favoriteCount: 0, imageURLs: []
        )
        try await store.saveTopic(topic)
        for (index, entries) in [[first], [first, second]].enumerated() {
            try await store.savePage(OfflineTopicPage(
                topicID: topic.id, pageNumber: index + 1, title: topic.title, entries: entries
            ))
        }
        let temporary = root.appendingPathComponent("incoming")
        try Data([1, 2, 3]).write(to: temporary)
        let local = try await store.saveMedia(from: temporary, topicID: topic.id, sourceURL: image)
        let reader = OfflineTopicReaderViewModel(store: store)
        let prefs = try preferences()
        await reader.load(topicID: topic.id, theme: AppTheme.dark.palette, preferences: prefs)
        XCTAssertNil(reader.error)
        XCTAssertFalse(reader.isLoading)
        XCTAssertTrue(reader.hasDownloadedEntries)
        XCTAssertEqual(reader.visibleEntries.map(\.id), ["42", "43"])
        let rendered = try XCTUnwrap(reader.entries.first)
        XCTAssertTrue(rendered.attributedContent?.string.contains("ilk entry") == true)
        XCTAssertEqual(rendered.localImageURLs, [local])
        XCTAssertEqual(rendered.localAvatarURL, local)
        XCTAssertNil(reader.entries.last?.localAvatarURL)
        await reader.toggleRead(entryID: "42")
        await reader.toggleHidingReadEntries()
        XCTAssertEqual(reader.visibleEntries.map(\.id), ["43"])
        let reopened = OfflineTopicReaderViewModel(store: OfflineTopicStore(rootURL: root))
        await reopened.load(topicID: topic.id, theme: AppTheme.light.palette, preferences: prefs)
        XCTAssertTrue(reopened.isRead("42"))
        XCTAssertEqual(reopened.visibleEntries.map(\.id), ["43"])
        await reopened.toggleRead(entryID: "42")
        XCTAssertEqual(reopened.visibleEntries.map(\.id), ["42", "43"])
    }

    func testMissingDownloadShowsRecoverableErrorAndDoesNotCreateReadState() async throws {
        let reader = OfflineTopicReaderViewModel(store: OfflineTopicStore(rootURL: root))
        await reader.toggleRead(entryID: "1")
        await reader.toggleHidingReadEntries()
        await reader.load(topicID: "missing", theme: AppTheme.dark.palette, preferences: try preferences())
        XCTAssertEqual(reader.error, OfflineTopicStoreError.missingTopic.localizedDescription)
        XCTAssertFalse(reader.isLoading)
        XCTAssertFalse(reader.hasDownloadedEntries)
        XCTAssertFalse(reader.isRead("1"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }
}
