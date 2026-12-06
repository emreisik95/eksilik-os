import XCTest
@testable import EksilikApp

final class OfflineTopicStoreTests: XCTestCase {
    func testAtomicRoundTripProgressAndDeletion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineTopicStore(rootURL: root)
        let topic = OfflineTopic(
            title: "offline test",
            request: TopicRequest(link: "/offline-test--42"),
            contentMode: .normal,
            pageLimit: .fivePages,
            totalPages: 2
        )
        let entry = OfflineEntry(id: "1", contentHTML: "one", authorNick: "a", authorID: "a", authorAvatarURL: nil, date: "d", favoriteCount: 0, imageURLs: [])

        try await store.saveTopic(topic)
        try await store.savePage(OfflineTopicPage(topicID: topic.id, pageNumber: 1, title: topic.title, entries: [entry]))

        let loadedTopic = try await store.loadTopic(id: topic.id)
        let loadedPage = try await store.loadPage(topicID: topic.id, pageNumber: 1)
        XCTAssertEqual(loadedTopic.completedPages, [1])
        XCTAssertEqual(loadedPage.entries.map(\.id), ["1"])

        try await store.deleteTopic(id: topic.id)
        let remainingTopics = try await store.listTopics()
        XCTAssertTrue(remainingTopics.isEmpty)
    }

    func testOrderedEntryDeduplicationKeepsFirstValue() {
        let first = OfflineEntry(id: "1", contentHTML: "first", authorNick: "a", authorID: "a", authorAvatarURL: nil, date: "", favoriteCount: 0, imageURLs: [])
        let replacement = OfflineEntry(id: "1", contentHTML: "replacement", authorNick: "a", authorID: "a", authorAvatarURL: nil, date: "", favoriteCount: 0, imageURLs: [])

        XCTAssertEqual(OfflineEntry.orderedUnique([first, replacement]).map(\.contentHTML), ["first"])
    }

    func testReadEntryStatePersistsAndCanBeCleared() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineTopicStore(rootURL: root)
        let topic = OfflineTopic(
            title: "offline test",
            request: TopicRequest(link: "/offline-test--42"),
            contentMode: .normal,
            pageLimit: .fivePages,
            totalPages: 1
        )
        try await store.saveTopic(topic)

        _ = try await store.setEntryRead(topicID: topic.id, entryID: "1", isRead: true)
        let markedState = try await store.loadReadState(topicID: topic.id)
        XCTAssertTrue(markedState.isRead("1"))

        _ = try await store.setEntryRead(topicID: topic.id, entryID: "1", isRead: false)
        let clearedState = try await store.loadReadState(topicID: topic.id)
        XCTAssertFalse(clearedState.isRead("1"))
    }

    func testHideReadEntriesPreferencePersists() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineTopicStore(rootURL: root)
        let topic = OfflineTopic(
            title: "offline test",
            request: TopicRequest(link: "/offline-test--42"),
            contentMode: .normal,
            pageLimit: .fivePages,
            totalPages: 1
        )
        try await store.saveTopic(topic)

        _ = try await store.setHidesReadEntries(topicID: topic.id, hides: true)

        let reloadedState = try await store.loadReadState(topicID: topic.id)
        XCTAssertTrue(reloadedState.hidesReadEntries)
    }

    func testFailedImageReplacementKeepsTheReadableOfflineCopyUntilANewDownloadSucceeds() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = OfflineTopicStore(rootURL: root)
        let source = "https://media.invalid/image.jpg"
        let incoming = root.appendingPathComponent("incoming-file")
        let original = Data([1, 2, 3])
        try original.write(to: incoming)
        let saved = try await store.saveMedia(from: incoming, topicID: "orchard", sourceURL: source)

        do {
            _ = try await store.saveMedia(from: incoming, topicID: "orchard", sourceURL: source)
            XCTFail("A vanished temporary download should throw")
        } catch {
            let recovered = await store.localMediaURL(topicID: "orchard", sourceURL: source)
            XCTAssertEqual(recovered, saved)
            XCTAssertEqual(try Data(contentsOf: saved), original)
        }

        let updated = Data([4, 5, 6])
        try updated.write(to: incoming)
        let replaced = try await store.saveMedia(from: incoming, topicID: "orchard", sourceURL: source)
        XCTAssertEqual(replaced, saved)
        XCTAssertEqual(try Data(contentsOf: replaced), updated)
        XCTAssertFalse(FileManager.default.fileExists(atPath: incoming.path))
    }

    func testTopicWithoutReadStatePreservesNewReadMarksAcrossPageSavesAndReload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineTopicStore(rootURL: root)
        let folder = root.appendingPathComponent("saved-topic")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifestJSON = """
        {"id":"saved-topic","title":"test","request":{"path":"test--42","queryItems":[]},
         "contentMode":"normal","pageLimit":"fivePages","totalPages":2,"completedPages":[],
         "createdAt":"2025-01-01T00:00:00Z","updatedAt":"2025-01-01T00:00:00Z","status":"queued"}
        """
        try Data(manifestJSON.utf8).write(to: folder.appendingPathComponent("manifest.json"))
        let topic = try await store.loadTopic(id: "saved-topic")
        let entry = OfflineEntry(
            id: "42", contentHTML: "one", authorNick: "a", authorID: "a", authorAvatarURL: nil,
            date: "d", favoriteCount: 0, imageURLs: []
        )
        let firstPage = OfflineTopicPage(topicID: topic.id, pageNumber: 1, title: topic.title, entries: [entry])
        try await store.savePage(firstPage)
        let legacyState = try await store.loadReadState(topicID: topic.id)
        XCTAssertEqual(legacyState.readEntryIDs, [])
        XCTAssertFalse(legacyState.hidesReadEntries)

        _ = try await store.setEntryRead(topicID: topic.id, entryID: "42", isRead: true)
        let nextPage = OfflineTopicPage(topicID: topic.id, pageNumber: 2, title: topic.title, entries: [])
        try await store.savePage(nextPage)
        _ = try await store.setHidesReadEntries(topicID: topic.id, hides: true)
        try await store.savePage(firstPage)

        let reopened = OfflineTopicStore(rootURL: root)
        let state = try await reopened.loadReadState(topicID: topic.id)
        let manifest = try await reopened.loadTopic(id: topic.id)
        XCTAssertEqual(state.readEntryIDs, ["42"])
        XCTAssertTrue(state.hidesReadEntries)
        XCTAssertEqual(manifest.completedPages, [1, 2])
    }

    func testCorruptManifestIsQuarantined() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineTopicStore(rootURL: root)
        let topic = OfflineTopic(
            title: "offline test",
            request: TopicRequest(link: "/offline-test--42"),
            contentMode: .normal,
            pageLimit: .fivePages,
            totalPages: 1
        )
        try await store.saveTopic(topic)
        let directory = root.appendingPathComponent(topic.id, isDirectory: true)
        try Data("not-json".utf8).write(to: directory.appendingPathComponent("manifest.json"), options: .atomic)

        let topics = try await store.listTopics()
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertTrue(topics.isEmpty)
        XCTAssertTrue(files.contains { $0.hasPrefix("manifest-corrupt-") })
    }
}
