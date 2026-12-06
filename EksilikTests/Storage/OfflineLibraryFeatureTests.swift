import XCTest
@testable import EksilikApp

@MainActor
final class OfflineLibraryFeatureTests: XCTestCase {
    func testLibraryShowsBothTypesAndUpdatesAfterCancelRetryAndDeletion() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineTopicStore(rootURL: directory.appendingPathComponent("topics"))
        let articles = OfflineSeylerStore(rootURL: directory.appendingPathComponent("articles"))
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let manager = OfflineDownloadManager(
            store: store,
            firstPage: { _ in throw URLError(.notConnectedToInternet) },
            sessionFactory: { _, _ in session }
        )
        let model = OfflineLibraryViewModel(store: store, seylerStore: articles, manager: manager)
        await model.load()
        XCTAssertTrue(model.items.isEmpty && model.seylerItems.isEmpty)
        let topic = OfflineTopic(
            title: "gece", request: TopicRequest(link: "/gece--1"), contentMode: .normal,
            pageLimit: .fivePages, totalPages: 1
        )
        try await store.saveTopic(topic)
        try await store.savePage(OfflineTopicPage(topicID: topic.id, pageNumber: 1, title: topic.title, entries: []))
        let url = try XCTUnwrap(URL(string: "https://eksiseyler.com/ilk"))
        let article = SeylerArticle(
            sourceURL: url, title: "yazı", summary: nil, category: "bilim", date: nil,
            readCount: nil, shareCount: nil, heroImageURL: nil, authors: [], blocks: [.paragraph("metin")]
        )
        let saved = try await articles.saveArticle(article)
        await model.load()
        let item = try XCTUnwrap(model.items.first)
        let story = try XCTUnwrap(model.seylerItems.first)
        XCTAssertEqual(item.id, topic.id)
        XCTAssertGreaterThan(item.storageSize, 0)
        XCTAssertEqual(story.id, saved.id)
        XCTAssertGreaterThan(story.storageSize, 0)
        await model.cancel(topic)
        XCTAssertEqual(model.items.first?.topic.status, .cancelled)
        await model.retry(topic)
        XCTAssertEqual(model.items.first?.topic.status, .completed)
        await model.delete(story)
        XCTAssertTrue(model.seylerItems.isEmpty)
        XCTAssertEqual(model.items.map(\.id), [topic.id])
        await model.delete(topic)
        XCTAssertTrue(model.items.isEmpty)
        await model.retry(topic)
        XCTAssertEqual(model.error, OfflineTopicStoreError.missingTopic.localizedDescription)
        await model.load()
        XCTAssertFalse(model.isLoading)
        XCTAssertNil(model.error)
    }
}
