import XCTest
@testable import EksilikApp

func homeReply(_ html: String, status: Int = 200) -> BrowserFetchResponse {
    BrowserFetchResponse(data: Data(html.utf8), statusCode: status, headers: [:])
}

private func topicsPage(_ names: [String], page: Int = 1, pages: Int = 3) -> String {
    let items = names.map { name in
        "<li><a href='/\(name)--\(name)'>\(name) <small>9</small></a></li>"
    }.joined()
    return """
        <ul class='topic-list partial mobile'>\(items)</ul>
        <div class='pager' data-currentpage='\(page)' data-pagecount='\(pages)'></div>
        """
}

actor HomeRequests {
    private(set) var paths: [String] = []

    func record(_ request: URLRequest) -> Int {
        let path = request.url?.path ?? ""
        let key = path + (request.url?.query.map { "?" + $0 } ?? "")
        paths.append(key)
        return paths.filter { $0 == key }.count
    }
}

actor HomePause {
    private var pending: CheckedContinuation<Void, Never>?
    private var finished = false

    func wait(_ started: XCTestExpectation) async {
        if finished { return }
        await withCheckedContinuation {
            pending = $0
            started.fulfill()
        }
    }

    func release() {
        finished = true
        pending?.resume()
        pending = nil
    }
}

@MainActor
final class HomeFeedFeatureTests: XCTestCase {
    private func transport(_ fetch: @escaping @Sendable (URLRequest) async -> BrowserFetchResponse) -> HTTPClient {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return HTTPClient(session: session, browserFetch: { request in await fetch(request) })
    }

    private func uniqueDefaults() throws -> UserDefaults {
        let name = "HomeFeedFeatureTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    func testBlockedTopicsAreRemovedFromRowsAndThePersistedWidgetSnapshot() async throws {
        let defaults = try uniqueDefaults()
        let cache = WidgetSnapshotStore(defaults: defaults)
        let blocked = BlockedTopicStore(defaults: defaults)
        blocked.block("sakli")
        var reloads = 0
        let names = ["ilk", "SAKLI", "İkinci"] + (1 ... 17).map { "konu\($0)" }
        let service = TopicService(client: transport { request in
            guard request.url?.path == "/basliklar/gundem" else { return homeReply("", status: 404) }
            return homeReply(topicsPage(names))
        })
        let view = TopicListViewModel(
            listType: .popular, topicService: service, snapshotStore: cache, reloadWidget: { reloads += 1 }
        )
        view.configure(blockedStore: blocked)
        await view.loadTopics()
        XCTAssertNil(view.error)
        XCTAssertFalse(view.topics.contains { $0.title == "SAKLI" })
        let snapshot = try XCTUnwrap(cache.load(source: .popular))
        XCTAssertEqual(snapshot.items.count, 15)
        XCTAssertEqual(snapshot.items.map(\.title), Array(view.topics.map(\.title).prefix(15)))
        XCTAssertEqual(snapshot.items.first?.metadata, "9")
        view.blockTopic("İkinci")
        XCTAssertTrue(BlockedTopicStore(defaults: defaults).isBlocked("İkinci"))
        XCTAssertFalse(view.topics.contains { $0.title == "İkinci" })
        XCTAssertFalse(try XCTUnwrap(cache.load(source: .popular)).items.contains { $0.title == "İkinci" })
        XCTAssertEqual(reloads, 2)
        XCTAssertNil(cache.load(source: .following))
    }

    func testRefreshInvalidatesAnOldPageAndKeepsTheNewPageLockedUntilItFinishes() async throws {
        let record = HomeRequests()
        let old = HomePause()
        let newPage = HomePause()
        let oldStarted = expectation(description: "old page began")
        let newStarted = expectation(description: "new page began")
        let service = TopicService(client: transport { request in
            let attempt = await record.record(request)
            if request.url?.query == "p=2" {
                if attempt == 1 {
                    await old.wait(oldStarted)
                    return homeReply(topicsPage(["eski"], page: 2))
                }
                await newPage.wait(newStarted)
                return homeReply(topicsPage(["yeni", "devam"], page: 2))
            }
            if request.url?.query == "p=3" { return homeReply(topicsPage(["devam"], page: 3)) }
            return homeReply(topicsPage([attempt == 1 ? "ilk" : "yeni"]))
        })
        let cache = WidgetSnapshotStore(defaults: try uniqueDefaults())
        let model = TopicListViewModel(
            listType: .popular, topicService: service, snapshotStore: cache, reloadWidget: {}
        )
        await model.loadTopics()
        let first = Task { await model.loadMore() }
        await fulfillment(of: [oldStarted], timeout: 5)
        await model.loadTopics()
        let next = Task { await model.loadMore() }
        await fulfillment(of: [newStarted], timeout: 5)
        await old.release()
        await first.value
        XCTAssertEqual(model.topics.map(\.title), ["yeni"])
        XCTAssertEqual(model.pagination.currentPage, 1)
        XCTAssertTrue(model.isLoadingMore)
        await newPage.release()
        await next.value
        XCTAssertEqual(model.topics.map(\.title), ["yeni", "devam"])
        XCTAssertTrue(model.hasMore)
        await model.loadMore()
        await model.loadMore()
        XCTAssertFalse(model.hasMore)
        let paths = await record.paths
        XCTAssertEqual(paths.count, 5)
        XCTAssertNil(model.error)
    }

    func testFailedPageCanRetryAndFailedRefreshPreservesCacheAndPagination() async throws {
        let record = HomeRequests()
        let cache = WidgetSnapshotStore(defaults: try uniqueDefaults())
        let service = TopicService(client: transport { request in
            let attempt = await record.record(request)
            switch (request.url?.path, attempt) {
            case ("/basliklar/bugun/1", 1): return homeReply(topicsPage(["a"]))
            case ("/basliklar/bugun/2", 2): return homeReply(topicsPage(["b"], page: 2))
            case ("/basliklar/bugun/3", _): return homeReply(topicsPage(["c"], page: 3))
            default: return homeReply("", status: 500)
            }
        })
        let model = TopicListViewModel(listType: .today, topicService: service, snapshotStore: cache, reloadWidget: {})
        await model.loadTopics()
        let old = cache.load(source: .today)
        await model.loadMore()
        XCTAssertNotNil(model.error)
        XCTAssertEqual(model.topics.map(\.title), ["a"])
        await model.loadMore()
        XCTAssertNil(model.error)
        XCTAssertEqual(model.pagination.currentPage, 2)
        await model.loadTopics()
        XCTAssertNotNil(model.error)
        XCTAssertEqual(cache.load(source: .today), old)
        await model.loadMore()
        XCTAssertEqual(model.topics.map(\.title), ["a", "b", "c"])
        XCTAssertFalse(model.isLoadingMore)
        XCTAssertFalse(model.hasMore)
    }

    func testEveryHomeListUsesItsOwnSourceAndSnapshotPolicy() async throws {
        struct Route {
            let list: TopicListViewModel.ListType
            let path: String?
            let widget: WidgetFeedSource?

            init(_ list: TopicListViewModel.ListType, _ path: String?, _ widget: WidgetFeedSource? = nil) {
                self.list = list
                self.path = path
                self.widget = widget
            }
        }

        let routes = [
            Route(.popular, "/basliklar/gundem", .popular), Route(.today, "/basliklar/bugun/1", .today),
            Route(.todayInHistory, "/basliklar/tarihte-bugun?year=1999"), Route(.events, "/basliklar/olay"),
            Route(.following, "/basliklar/takipentrymobile?p=1", .following),
            Route(.followingFavorites, "/basliklar/takipfavmobile?p=1"),
            Route(.latest, "/basliklar/son"), Route(.debe, "/debe", .debe), Route(.eksiSeyler, nil),
            Route(.kenar, "/basliklar/kenar"), Route(.caylaklar, "/basliklar/caylaklar/bugun"), Route(.cop, "/cop"),
            Route(.basiboslar, "/basliklar/basiboslar"),
        ]
        for route in routes {
            let record = HomeRequests()
            let cache = WidgetSnapshotStore(defaults: try uniqueDefaults())
            let service = TopicService(client: transport { request in
                _ = await record.record(request)
                return homeReply(topicsPage(["sonuç"]))
            })
            let model = TopicListViewModel(
                listType: route.list, topicService: service, snapshotStore: cache, reloadWidget: {}
            )
            model.year = 1999
            await model.loadTopics()
            let paths = await record.paths
            XCTAssertEqual(paths, [route.path].compactMap { $0 }, route.list.rawValue)
            XCTAssertEqual(model.topics.map(\.title), route.path == nil ? [] : ["sonuç"], route.list.rawValue)
            let cached = WidgetFeedSource.allCases.filter { cache.load(source: $0) != nil }
            XCTAssertEqual(cached, [route.widget].compactMap { $0 }, route.list.rawValue)
            if route.widget == .debe { XCTAssertEqual(cache.load(source: .debe)?.items.first?.subtitle, "debe") }
        }
    }
}
