import Combine
import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class FeedListRenderingTests: XCTestCase {
    private let digestList = """
        <ul class='topic-list'><li><a href='/entry/73?debe=true'>
        <span class='caption'>Winter Orchard</span></a></li></ul>
        """
    private let digestDetail = """
        <ul id='entry-item-list'><li data-author='Amber Atlas'><div class='content'>Harbor journal</div>
        <a class='entry-date permalink' href='/entry/73'>Monday</a></li></ul>
        """

    func testDigestExpandsAnEntryThenRemovesItOnEmptyRefreshAndShowsFailedRefresh() async throws {
        let requests = HomeRequests()
        let list = digestList
        let detail = digestDetail
        let model = DebeViewModel(client: client { request in
            let attempt = await requests.record(request)
            switch (request.url?.path, attempt) {
            case ("/debe", 1): return homeReply(list)
            case ("/entry/73", 1): return homeReply(detail)
            case ("/debe", 2): return homeReply("<ul class='topic-list'></ul>")
            case ("/debe", 3): return homeReply("", status: 500)
            default: XCTFail("Unexpected digest request"); return homeReply("", status: 404)
            }
        })
        let screen = try await loaded(DebeView(viewModel: model).navigationTitle("Daily digest"), model.$isLoading)
        var visible = try await text(screen)
        XCTAssertTrue(visible.contains("winter orchard"), visible)
        XCTAssertFalse(visible.contains("harbor journal"), visible)
        let entry = try XCTUnwrap(model.entries.first)
        await model.toggle(entry)
        visible = try await text(screen)
        for label in ["harbor journal", "amber atlas", "monday"] {
            XCTAssertTrue(visible.contains(label), visible)
        }
        await model.loadDebe()
        visible = try await text(screen)
        XCTAssertTrue(visible.contains("daily digest"), visible)
        XCTAssertFalse(visible.contains("orchard") || visible.contains("harbor"), visible)
        XCTAssertFalse(visible.contains("tekrar dene"), visible)
        await model.loadDebe()
        visible = try await text(screen)
        XCTAssertTrue(visible.contains("500") && visible.contains("tekrar dene"), visible)
        let paths = await requests.paths
        XCTAssertEqual(paths, ["/debe", "/entry/73", "/debe", "/debe"])
    }

    func testDigestShowsTitleInLinkedTabletModeWithoutFetchingItsDetail() async throws {
        let list = digestList
        let requests = HomeRequests()
        let model = DebeViewModel(client: client { request in
            _ = await requests.record(request)
            return homeReply(list)
        })
        let screen = try await loaded(DebeView(opensEntries: true, viewModel: model), model.$isLoading, width: 820)
        let visible = try await text(screen)
        XCTAssertTrue(visible.contains("winter orchard"), visible)
        XCTAssertFalse(visible.contains("harbor journal"), visible)
        let paths = await requests.paths
        XCTAssertEqual(paths, ["/debe"])
    }

    func testInboxShowsThreadsWithPreviewCountAndDateThenDistinguishesEmptyFromFailure() async throws {
        let inbox = """
            <div class='message-thread-list'><div class='thread unread'>
            <a href='/mesaj/7'><span class='username'>Silver Falcon</span><span class='message-count'>3</span>
            <p class='preview'>Forest report</p><time>Monday</time></a></div>
            <div class='thread'><a href='/mesaj/8'><span class='username'>Amber Atlas</span></a></div></div>
            <div class='pager' data-currentpage='1' data-pagecount='2'></div>
            """
        let spy = MessageTransportSpy(
            pages: [:], sequences: ["/mesaj": [inbox, "<div class='message-thread-list'></div>"]],
            exhaustedSequencesFail: true
        )
        let model = MessageListViewModel(messageService: MessageService(
            transport: spy, observePage: { _ in }, currentUsername: { nil }
        ))
        let screen = try await loaded(MessageListView(viewModel: model), model.$isLoading)
        var visible = try await text(screen)
        for label in ["silver falcon", "amber atlas", "forest report", "monday", "3 mesaj"] {
            XCTAssertTrue(visible.contains(label), visible)
        }
        await model.loadMessages()
        visible = try await text(screen)
        XCTAssertTrue(visible.contains("mesaj bulunamad"), visible)
        XCTAssertFalse(visible.contains("silver falcon") || visible.contains("tekrar dene"), visible)
        await model.loadMessages()
        visible = try await text(screen)
        XCTAssertTrue(visible.contains("tekrar dene"), visible)
        XCTAssertFalse(visible.contains("mesaj bulunamad"), visible)
        XCTAssertEqual(spy.fetched, Array(repeating: "/mesaj", count: 3))
    }

    func testConnectionsDisplayMutualBadgesThenDistinguishEmptyAndFailedRefresh() async throws {
        let contacts = """
            <ul id='follow-list'><li data-reverse-follow='true'>
            <a id='follows-nick' href='/biri/winter-finch'>Winter Finch</a>
            <a id='buddy-link' class='relation-link remove-relation'>takip ediliyor</a>
            </li><li><a id='follows-nick' href='/biri/harbor-atlas'>Harbor Atlas</a></li></ul>
            """
        let requests = HomeRequests()
        let service = UserService(client: client { request in
            switch await requests.record(request) {
            case 1: return homeReply(contacts)
            case 2: return homeReply("<ul id='follow-list'></ul>")
            default: return homeReply("", status: 500)
            }
        })
        let model = ProfileConnectionsViewModel(path: "/takipci/winter", title: "Garden circle", userService: service)
        let screen = try await loaded(ProfileConnectionsView(viewModel: model), model.$isLoading)
        var visible = try await text(screen)
        for label in ["garden circle", "winter finch", "harbor atlas", "seni takip ediyor", "takiptesin"] {
            XCTAssertTrue(visible.contains(label), visible)
        }
        await model.load(force: true)
        visible = try await text(screen)
        XCTAssertTrue(visible.contains("kimse gorunmuyor"), visible)
        XCTAssertFalse(visible.contains("winter finch") || visible.contains("tekrar dene"), visible)
        await model.load(force: true)
        XCTAssertNotNil(model.error)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        repeat {
            visible = try await text(screen)
            if visible.contains("500") && visible.contains("tekrar dene") { break }
            try await Task.sleep(for: .milliseconds(50))
        } while ContinuousClock.now < deadline
        XCTAssertTrue(visible.contains("500") && visible.contains("tekrar dene"), visible)
        XCTAssertFalse(visible.contains("kimse gorunmuyor"), visible)
        let paths = await requests.paths
        XCTAssertEqual(paths, Array(repeating: "/takipci/winter", count: 3))
    }

    private func client(_ reply: @escaping @Sendable (URLRequest) async -> BrowserFetchResponse) -> HTTPClient {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return HTTPClient(session: session, browserFetch: { await reply($0) })
    }

    private func loaded(
        _ content: some View, _ loading: Published<Bool>.Publisher, width: CGFloat = 390
    ) async throws -> UIWindow {
        let finished = expectation(description: "The list completed its initial request")
        let subscription = loading.dropFirst().filter { !$0 }.prefix(1).sink { _ in finished.fulfill() }
        defer { subscription.cancel() }
        let window = try hostFixtureScreen(content, width: width)
        await fulfillment(of: [finished], timeout: 5)
        return window
    }

    private func text(_ window: UIWindow) async throws -> String {
        try await fixtureScreenText(window).map(\.text).joined(separator: "\n")
    }
}
