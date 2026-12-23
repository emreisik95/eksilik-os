import Foundation
import WidgetKit
import XCTest

final class WidgetTimelineTests: XCTestCase {
    private let clock = Date(timeIntervalSince1970: 1_800_000_000)
    private var store: WidgetSnapshotStore!
    private var fixture: WidgetFixture!

    override func setUpWithError() throws {
        fixture = try WidgetFixture()
        store = fixture.services.snapshots
    }

    override func tearDown() {
        fixture.remove()
    }

    private func intent(_ source: WidgetSource, username: String? = nil) -> EksilikWidgetIntent {
        let intent = EksilikWidgetIntent()
        intent.source = source
        intent.theme = .twitter
        intent.username = username
        return intent
    }

    private func provider(
        _ load: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) -> TopicsProvider {
        TopicsProvider(services: fixture.services(at: clock, load: load))
    }

    private func response(_ request: URLRequest, html: String, status: Int = 200) throws -> (
        Data, URLResponse
    ) {
        let url = try XCTUnwrap(request.url)
        let response = try XCTUnwrap(
            HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil))
        return (Data(html.utf8), response)
    }

    private var topicList: String {
        "<ul class='topic-list'>"
            + (1...20).map {
                "<li><a href='/baslik--\($0)'>başlık \($0)<small>\($0)</small></a></li>"
            }.joined() + "</ul>"
    }

    func testPublicSourcesRequestParseLimitCacheAndRestoreIndependently() async throws {
        for (source, path, cache) in [
            (WidgetSource.gundem, "/basliklar/gundem", WidgetFeedSource.popular),
            (.bugun, "/basliklar/bugun/1", .today),
        ] {
            let online = provider { request in
                XCTAssertEqual(request.url?.host, "eksisozluk.com")
                XCTAssertEqual(request.url?.path, path)
                XCTAssertEqual(request.timeoutInterval, 10)
                XCTAssertTrue(request.value(forHTTPHeaderField: "User-Agent")?.contains("iPhone") == true)
                return try self.response(request, html: self.topicList)
            }
            let current = await online.snapshot(for: intent(source), isPreview: false)
            XCTAssertEqual(current.date, clock)
            XCTAssertEqual(current.source, source)
            XCTAssertEqual(current.theme, .twitter)
            XCTAssertEqual(current.topics.count, 20)
            XCTAssertEqual(current.topics.first?.metadata, "1")
            let saved = try XCTUnwrap(store.load(source: cache))
            XCTAssertEqual(saved.items, current.topics)
            XCTAssertEqual(saved.updatedAt, clock)
            let offline = provider { _ in throw URLError(.notConnectedToInternet) }
            let result = await offline.timeline(for: intent(source))
            XCTAssertEqual(result.entries.first?.topics, saved.items)
            XCTAssertEqual(result.policy, .after(clock.addingTimeInterval(1_800)))
        }
    }

    func testPreviewAndFollowingNeverMakeNetworkRequests() async {
        let reader = provider { _ in
            XCTFail("Preview and following must use local data")
            throw URLError(.unsupportedURL)
        }
        let item = WidgetFeedItem(title: "yalnız takipte", subtitle: nil, metadata: "12", link: "/ozel--42")
        for items in [[], [item]] {
            store.save(WidgetFeedSnapshot(source: .following, items: items, updatedAt: clock))
            let preview = await reader.snapshot(for: intent(.following), isPreview: true)
            XCTAssertEqual(preview.topics, WidgetSample.topics)
            XCTAssertNil(preview.username)
            let entry = await reader.snapshot(for: intent(.following), isPreview: false)
            XCTAssertEqual(
                entry.topics.first?.title, items.first?.title ?? "takip akışı için uygulamayı bir kez aç")
        }
        store.clear(source: .following)
        let absent = await reader.timeline(for: intent(.following))
        XCTAssertEqual(absent.entries.first?.topics.first?.link, "")
    }

    func testUnusableResponsesPreserveLastGoodPublicSnapshot() async throws {
        let item = WidgetFeedItem(title: "son kayıt", subtitle: nil, metadata: nil, link: "/kayit--1")
        let old = clock.addingTimeInterval(-WidgetServices.freshness)
        store.save(.init(source: .popular, items: [item], updatedAt: old))
        for payload in ["httpError", "invalidUtf8", "empty", "nonHTTP"] {
            let reader = provider { request in
                switch payload {
                case "httpError": return try self.response(request, html: self.topicList, status: 503)
                case "invalidUtf8":
                    return (Data([0xff]), try self.response(request, html: "").1)
                case "nonHTTP":
                    return (
                        Data(self.topicList.utf8),
                        URLResponse(
                            url: try XCTUnwrap(request.url), mimeType: nil, expectedContentLength: 0,
                            textEncodingName: nil)
                    )
                default: return try self.response(request, html: "<html></html>")
                }
            }
            let entry = await reader.snapshot(for: intent(.gundem), isPreview: false)
            XCTAssertEqual(entry.topics, [item], payload)
            XCTAssertEqual(store.load(source: .popular)?.items, [item], payload)
        }
        store.clear(source: .popular)
        let broken = provider { _ in throw URLError(.timedOut) }
        for source in [WidgetSource.gundem, .caylaklar, .user] {
            let entry = await broken.snapshot(for: intent(source, username: "okur"), isPreview: false)
            XCTAssertEqual(entry.topics.first?.title, "akış şu an yüklenemedi")
        }
    }

    func testDebeFiltersEntryLinksAndCaylakDoesNotPollutePublicCaches() async {
        let reader = provider { request in
            if request.url?.path == "/debe" {
                return try self.response(
                    request,
                    html:
                        "<a href='/entry/99'><span class='caption'>okunan</span></a><a href='/x'>reklam</a>"
                )
            }
            XCTAssertEqual(request.url?.path, "/basliklar/caylaklar/bugun")
            return try self.response(request, html: self.topicList)
        }
        let debe = await reader.snapshot(for: intent(.debe), isPreview: false)
        XCTAssertEqual(debe.topics.map(\.link), ["/entry/99"])
        XCTAssertEqual(store.load(source: .debe)?.items, debe.topics)
        let caylak = await reader.snapshot(for: intent(.caylaklar), isPreview: false)
        XCTAssertEqual(caylak.topics.count, 20)
        XCTAssertNil(store.load(source: .popular))
    }

    func testUserTimelineEncodesOnePathComponentScopesQuickIndexAndSkipsSharedSnapshots() async throws {
        let invalid = provider { _ in
            XCTFail("No username")
            throw URLError(.badURL)
        }
        for name in [nil, "", " \n "] as [String?] {
            let entry = await invalid.snapshot(for: intent(.user, username: name), isPreview: false)
            XCTAssertEqual(entry.topics.first?.title, "kullanıcı adı giriniz")
        }
        for quickIndex in [false, true] {
            // Each page shape needs its own cache; a shared one would answer the second request.
            let fixture = try WidgetFixture()
            defer { fixture.remove() }
            let reader = TopicsProvider(services: fixture.services(at: clock) { request in
                let url = try XCTUnwrap(request.url)
                XCTAssertTrue(url.absoluteString.hasSuffix("/biri/%C3%A7ay%2Fkahve%20%3F"))
                XCTAssertNil(url.query)
                let html =
                    quickIndex
                    ? "<a href='/not--1'>ignore</a><div id='QUICK-INDEX'>" + self.topicList : self.topicList
                return try self.response(request, html: html)
            })
            let entry = await reader.snapshot(
                for: intent(.user, username: " çay/kahve ? "), isPreview: false)
            XCTAssertEqual(entry.topics.count, quickIndex ? 10 : 20)
            XCTAssertEqual(entry.topics.first?.link, "/baslik--1")
            XCTAssertNil(fixture.services.snapshots.load(source: .user))
        }
    }
}
