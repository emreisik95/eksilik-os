import XCTest
@testable import EksilikApp

final class OfflineDownloadManagerTests: XCTestCase {
    func testSukelaDownloadPersistsFilteredPagesAndMediaForOfflineReading() async throws {
        let path = "archive-\(UUID().uuidString)"
        let image = "https://images.example.invalid/\(path).jpg"
        let harness = harness { request in
            XCTAssertEqual(request.entryFilter, .niceAllTime)
            XCTAssertEqual(request.queryItems.last, TopicQueryItem(name: "p", value: "1"))
            let html = DownloadFixture.page(number: 1, title: "", image: image)
            return EntryPageParser.parse(html: html, currentUsername: nil)
        }

        let topic = try await harness.manager.startDownload(
            title: "Arşiv", request: TopicRequest(link: "/\(path)?p=9&a=dailynice"),
            contentMode: .sukela, pageLimit: .fivePages
        )
        let store = harness.store
        try await waitUntil {
            let manifest = try await store.loadTopic(id: topic.id)
            let cachedImage = await store.localMediaURL(topicID: topic.id, sourceURL: image)
            return manifest.status == .completed && cachedImage != nil
        }
        let manifest = try await store.loadTopic(id: topic.id)
        let first = try await store.loadPage(topicID: topic.id, pageNumber: 1)
        let second = try await store.loadPage(topicID: topic.id, pageNumber: 2)
        let entries = try await store.loadAllEntries(topicID: topic.id)
        let cached = await store.localMediaURL(topicID: topic.id, sourceURL: image)
        let cachedURL = try XCTUnwrap(cached)

        XCTAssertEqual(first.title, "Arşiv")
        XCTAssertEqual(second.title, "İkinci sayfa")
        XCTAssertEqual(manifest.completedPages, [1, 2])
        XCTAssertEqual(manifest.progress, 1)
        XCTAssertEqual(entries.map(\.id), ["11", "22"])
        XCTAssertEqual(try Data(contentsOf: cachedURL), Data([1, 2, 3]))
        let media = try XCTUnwrap(DownloadFixture.journal.requests(for: "/\(path).jpg").first)
        XCTAssertEqual(media.value(forHTTPHeaderField: "Referer"), EksiRouter.baseURL + "/")
        XCTAssertTrue(media.value(forHTTPHeaderField: "Accept")?.contains("image/") == true)
        let page = try XCTUnwrap(DownloadFixture.journal.requests(for: "/\(path)").first)
        let pageURL = try XCTUnwrap(page.url)
        XCTAssertEqual(TopicRequest(link: pageURL.absoluteString).entryFilter, .niceAllTime)
        XCTAssertEqual(TopicRequest(link: pageURL.absoluteString).queryItems.last?.value, "2")

        try await harness.manager.delete(topicID: topic.id)
        let library = try await store.listTopics()
        XCTAssertEqual(library.count, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cachedURL.path))
    }

    func testRetryExhaustionKeepsCompletedPagesAndManualRetryRepairsTheLibrary() async throws {
        let path = "failure-\(UUID().uuidString)"
        let harness = harness()
        let topic = try await harness.manager.startDownload(
            title: "Kayıt", request: TopicRequest(link: path), contentMode: .normal, pageLimit: .allPages
        )
        try await waitUntil { try await harness.store.loadTopic(id: topic.id).status == .failed }
        let partial = try await harness.store.loadTopic(id: topic.id)
        XCTAssertEqual(partial.completedPages, [1])
        XCTAssertEqual(partial.progress, 0.5)
        XCTAssertNotNil(partial.errorMessage)
        XCTAssertEqual(DownloadFixture.journal.requests(for: "/\(path)").count, 3)

        try await harness.manager.retry(topicID: topic.id)
        try await waitUntil { try await harness.store.loadTopic(id: topic.id).status == .completed }
        try await harness.manager.retry(topicID: topic.id)
        let repaired = try await harness.store.loadTopic(id: topic.id)
        XCTAssertEqual(repaired.completedPages, [1, 2])
        XCTAssertEqual(repaired.status, .completed)
        XCTAssertNil(repaired.errorMessage)
        XCTAssertEqual(DownloadFixture.journal.requests(for: "/\(path)").count, 4)
    }

    func testCancelSelectsOnlyItsTopicAndRetryResumesTheHeldPage() async throws {
        let harness = harness()
        let paths = (0..<2).map { _ in "hold-\(UUID().uuidString)" }
        var topics: [OfflineTopic] = []
        for path in paths {
            let topic = try await harness.manager.startDownload(
                title: path, request: TopicRequest(link: path), contentMode: .normal, pageLimit: .allPages
            )
            topics.append(topic)
        }
        try await waitUntil { paths.allSatisfy { !DownloadFixture.journal.requests(for: "/\($0)").isEmpty } }
        harness.manager.activate()
        await harness.manager.cancel(topicID: topics[0].id)
        let cancelled = try await harness.store.loadTopic(id: topics[0].id)
        let active = try await harness.store.loadTopic(id: topics[1].id)
        XCTAssertEqual(cancelled.status, .cancelled)
        XCTAssertEqual(active.status, .downloading)
        XCTAssertEqual(cancelled.completedPages, [1])

        try await harness.manager.retry(topicID: cancelled.id)
        try await waitUntil { try await harness.store.loadTopic(id: cancelled.id).status == .completed }
        XCTAssertEqual(DownloadFixture.journal.requests(for: "/\(paths[0])").count, 2)
        XCTAssertEqual(DownloadFixture.journal.requests(for: "/\(paths[1])").count, 1)
        try await harness.manager.delete(topicID: active.id)
        let remaining = try await harness.store.listTopics()
        XCTAssertEqual(remaining.map(\.id), [cancelled.id])
    }

    func testMissingOptionalMediaDoesNotInvalidateACompletedPage() async throws {
        let image = "https://images.example.invalid/missing-\(UUID().uuidString).jpg"
        let harness = harness { _ in
            let html = DownloadFixture.page(number: 1, image: image, pages: 1)
            return EntryPageParser.parse(html: html, currentUsername: nil)
        }
        let topic = try await harness.manager.startDownload(
            title: "Resim", request: TopicRequest(link: "resim"), contentMode: .normal, pageLimit: .allPages
        )
        let imagePath = try XCTUnwrap(URL(string: image)?.path)
        try await waitUntil { DownloadFixture.journal.requests(for: imagePath).count == 3 }
        let manifest = try await harness.store.loadTopic(id: topic.id)
        let cached = await harness.store.localMediaURL(topicID: topic.id, sourceURL: image)
        XCTAssertEqual(manifest.status, .completed)
        XCTAssertNil(manifest.errorMessage)
        XCTAssertNil(cached)
        let entries = try await harness.store.loadAllEntries(topicID: topic.id)
        XCTAssertEqual(entries.map(\.id), ["11"])
    }

    func testInitialFailureLeavesNoPartialLibraryOrSession() async throws {
        let harness = harness { _ in throw URLError(.notConnectedToInternet) }
        do {
            _ = try await harness.manager.startDownload(
                title: "Başlık", request: TopicRequest(link: "first"), contentMode: .normal, pageLimit: .allPages
            )
            XCTFail("First page failure should propagate")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .notConnectedToInternet)
        }
        let library = try await harness.store.listTopics()
        XCTAssertTrue(library.isEmpty)
        XCTAssertNil(harness.transport.session)
        do {
            try await harness.manager.retry(topicID: "absent")
            XCTFail("Missing topics cannot be retried")
        } catch OfflineTopicStoreError.missingTopic {}
    }

    func testReconnectionDeliversTheSystemCompletionOnTheMainQueueOnce() async throws {
        let harness = harness()
        let delivered = expectation(description: "background session completion")
        delivered.assertForOverFulfill = true
        harness.manager.reconnect {
            XCTAssertTrue(Thread.isMainThread)
            delivered.fulfill()
        }
        let session = try XCTUnwrap(harness.transport.session)
        let foreign = session.downloadTask(with: try XCTUnwrap(URL(string: "https://unused.invalid")))
        foreign.taskDescription = "not an offline descriptor"
        harness.manager.urlSession(session, task: foreign, didCompleteWithError: URLError(.cancelled))
        harness.manager.urlSessionDidFinishEvents(forBackgroundURLSession: session)
        harness.manager.urlSessionDidFinishEvents(forBackgroundURLSession: session)
        await fulfillment(of: [delivered], timeout: 5)
        let library = try await harness.store.listTopics()
        XCTAssertTrue(library.isEmpty)
    }

    private func harness(
        fileManager: FileManager = .default,
        firstPage: @escaping (TopicRequest) async throws -> EntryPageParser.ParsedPage = { _ in
            EntryPageParser.parse(html: DownloadFixture.page(number: 1), currentUsername: nil)
        }
    ) -> OfflineHarness {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = OfflineTopicStore(rootURL: root, fileManager: fileManager)
        let transport = DownloadSession()
        let manager = OfflineDownloadManager(store: store, firstPage: firstPage, sessionFactory: transport.connect)
        addTeardownBlock {
            transport.session?.invalidateAndCancel()
            if FileManager.default.fileExists(atPath: root.path) {
                try FileManager.default.removeItem(at: root)
            }
        }
        return OfflineHarness(manager: manager, store: store, transport: transport)
    }

    private func waitUntil(_ predicate: () async throws -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(10))
        while clock.now < deadline {
            if try await predicate() { return }
            try await Task.sleep(for: .milliseconds(15))
        }
        throw URLError(.timedOut)
    }
}

extension OfflineDownloadManagerTests {
    func testMalformedPersistedPathFailsWithoutSendingAnInvalidRequest() async throws {
        let harness = harness()
        let legacy = Data(#"{"path":"/[invalid","queryItems":[]}"#.utf8)
        let request = try JSONDecoder().decode(TopicRequest.self, from: legacy)
        let topic = OfflineTopic(
            title: "kayıt", request: request, contentMode: .normal, pageLimit: .allPages, totalPages: 1
        )
        try await harness.store.saveTopic(topic)
        try await harness.manager.retry(topicID: topic.id)
        try await waitUntil { try await harness.store.loadTopic(id: topic.id).status == .failed }
        let failed = try await harness.store.loadTopic(id: topic.id)
        XCTAssertEqual(failed.errorMessage, NetworkError.invalidURL.localizedDescription)
        XCTAssertEqual(failed.completedPages, [])
        XCTAssertNil(harness.transport.session)
    }

    func testEmptySuccessResponseNeverMarksTheMissingPageComplete() async throws {
        let harness = harness()
        let topic = try await harness.manager.startDownload(
            title: "kayıt", request: TopicRequest(link: "empty-\(UUID().uuidString)"),
            contentMode: .normal, pageLimit: .allPages
        )
        try await waitUntil { try await harness.store.loadTopic(id: topic.id).status == .failed }
        let manifest = try await harness.store.loadTopic(id: topic.id)
        XCTAssertEqual(manifest.completedPages, [1])
        XCTAssertEqual(manifest.errorMessage, NetworkError.decodingFailed.localizedDescription)
    }

    func testBlockedPageFileKeepsManifestRecoverableAfterStorageIsRepaired() async throws {
        let harness = harness()
        let topic = OfflineTopic(
            title: "kayıt", request: TopicRequest(link: "disk-\(UUID().uuidString)"),
            contentMode: .normal, pageLimit: .allPages, totalPages: 2
        )
        try await harness.store.saveTopic(topic)
        try await harness.store.savePage(OfflineTopicPage(topicID: topic.id, pageNumber: 1, title: "ilk", entries: []))
        let root = await harness.store.rootURL
        let obstructed = root.appendingPathComponent("\(topic.id)/pages/page-0002.json")
        try FileManager.default.createDirectory(at: obstructed, withIntermediateDirectories: false)
        try await harness.manager.retry(topicID: topic.id)
        try await waitUntil { try await harness.store.loadTopic(id: topic.id).status == .failed }
        let partial = try await harness.store.loadTopic(id: topic.id)
        XCTAssertEqual(partial.completedPages, [1])
        try FileManager.default.removeItem(at: obstructed)
        try await harness.manager.retry(topicID: topic.id)
        try await waitUntil { try await harness.store.loadTopic(id: topic.id).status == .completed }
        let saved = try await harness.store.loadPage(topicID: topic.id, pageNumber: 2)
        XCTAssertEqual(saved.entries.map(\.id), ["22"])
    }

    func testMediaWriteFailuresCleanEveryStagingFileAndLeaveTheTopicReadable() async throws {
        let denied = UnwritableMediaStore()
        let image = "https://images.example.invalid/\(UUID().uuidString).jpg"
        let harness = harness(fileManager: denied) { _ in
            let html = DownloadFixture.page(number: 1, image: image, pages: 1)
            return EntryPageParser.parse(html: html, currentUsername: nil)
        }
        let topic = try await harness.manager.startDownload(
            title: "medya", request: TopicRequest(link: "medya"), contentMode: .normal, pageLimit: .allPages
        )
        try await waitUntil {
            let files = denied.stagingFiles
            return files.count == 3 && files.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) }
        }
        let manifest = try await harness.store.loadTopic(id: topic.id)
        XCTAssertEqual(manifest.status, .completed)
        let cached = await harness.store.localMediaURL(topicID: topic.id, sourceURL: image)
        XCTAssertNil(cached)
    }
}

private final class UnwritableMediaStore: FileManager, @unchecked Sendable {
    private var paths: [URL] = []
    private let lock = NSLock()

    var stagingFiles: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return paths
    }

    override func moveItem(at source: URL, to destination: URL) throws {
        if destination.deletingLastPathComponent().lastPathComponent == "media" {
            lock.lock()
            paths.append(source)
            lock.unlock()
            throw CocoaError(.fileWriteNoPermission)
        }
        try super.moveItem(at: source, to: destination)
    }
}

private struct OfflineHarness {
    let manager: OfflineDownloadManager
    let store: OfflineTopicStore
    let transport: DownloadSession
}

private final class DownloadSession {
    private(set) var session: URLSession?

    func connect(delegate: URLSessionDownloadDelegate, queue: OperationQueue) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DownloadFixture.self]
        let created = URLSession(configuration: config, delegate: delegate, delegateQueue: queue)
        session = created
        return created
    }
}

private final class RequestJournal: @unchecked Sendable {
    private var values: [String: [URLRequest]] = [:]
    private let lock = NSLock()

    func record(_ request: URLRequest) -> Int {
        lock.lock()
        defer { lock.unlock() }
        let path = request.url?.path ?? ""
        values[path, default: []].append(request)
        return values[path, default: []].count
    }

    func requests(for path: String) -> [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return values[path, default: []]
    }
}

private final class DownloadFixture: URLProtocol {
    static let journal = RequestJournal()

    static func page(number: Int, title: String = "İkinci sayfa", image: String? = nil, pages: Int = 2) -> String {
        let media = image.map { "<img src=\"\($0)\">" } ?? ""
        return """
        <h1 id="title" data-title="\(title)"></h1>
        <ul id="entry-item-list"><li data-author="yazar"><div class="content">sayfa \(number) \(media)</div>
        <a class="entry-date permalink" href="/entry/\(number)\(number)">bugün</a></li></ul>
        <div class="pager" data-currentpage="\(number)" data-pagecount="\(pages)"></div>
        """
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let attempt = Self.journal.record(request)
        if url.path.hasPrefix("/hold-") && attempt == 1 { return }
        let response: (status: Int, data: Data)
        if url.pathExtension == "jpg" {
            response = url.path.hasPrefix("/missing-") ? (404, Data()) : (200, Data([1, 2, 3]))
        } else if url.path.hasPrefix("/empty-") {
            response = (200, Data("<main>Kayıt bulunamadı</main>".utf8))
        } else if url.path.hasPrefix("/failure-") && attempt <= 3 {
            switch attempt {
            case 1:
                client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
                return
            case 2: response = (200, Data([0xff]))
            default: response = (403, Data())
            }
        } else {
            response = (200, Data(Self.page(number: 2).utf8))
        }
        guard let http = HTTPURLResponse(url: url, statusCode: response.status, httpVersion: nil, headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
