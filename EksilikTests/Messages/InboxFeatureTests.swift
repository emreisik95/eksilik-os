import XCTest
@testable import EksilikApp

private func inbox(_ id: String, page: Int) -> String {
    """
    <div class="message-thread-list"><div class="thread unread">
    <a href="/mesaj/\(id)"><span class="username">katılımcı</span><span class="message-count">2</span>
    <p class="preview">ilk mesaj</p><time>bugün</time></a></div></div>
    <div class="pager" data-currentpage="\(page)" data-pagecount="3"></div>
    """
}

private func service(_ transport: MessageTransport) -> MessageService {
    MessageService(transport: transport, observePage: { _ in }, currentUsername: { "ben" }, pauseBeforeRecheck: {})
}

private actor DeferredMessagePage: MessageTransport {
    typealias Fetch = (String, Int) async throws -> String
    private let fetch: Fetch
    private var calls = 0

    init(_ fetch: @escaping Fetch) {
        self.fetch = fetch
    }

    func fetchHTML(for endpoint: EksiEndpoint) async throws -> String {
        calls += 1
        return try await fetch(endpoint.path, calls)
    }

    func post(
        endpoint: EksiEndpoint, body: [String: String], csrfToken: String?
    ) throws -> (Data, HTTPURLResponse) {
        throw URLError(.unsupportedURL)
    }
}

private actor PendingMessagePage {
    private var pending: CheckedContinuation<Void, Never>?
    private var released = false

    func wait(_ began: XCTestExpectation) async {
        if released { return }
        await withCheckedContinuation {
            pending = $0
            began.fulfill()
        }
    }

    func finish() {
        released = true
        pending?.resume()
        pending = nil
    }
}

@MainActor
final class InboxFeatureTests: XCTestCase {
    func testInboxPaginationPreservesPreviousPageOnFailureAndSupportsRetry() async throws {
        let transport = DeferredMessagePage { path, attempt in
            switch (path, attempt) {
            case ("/mesaj", 1): return inbox("11", page: 1)
            case ("/mesaj?p=2", 3): return inbox("22", page: 2)
            default: throw NetworkError.requestFailed(statusCode: 500)
            }
        }
        let view = MessageListViewModel(messageService: service(transport))
        await view.loadMessages()
        let first = try XCTUnwrap(view.threads.first)
        XCTAssertEqual(first.link, "11")
        XCTAssertEqual(first.username, "katılımcı")
        XCTAssertEqual(first.preview, "ilk mesaj")
        XCTAssertEqual(first.messageCount, "2")
        XCTAssertTrue(first.isUnread)
        XCTAssertTrue(view.pagination.hasNextPage)
        await view.goToPage(2)
        XCTAssertEqual(view.error, NetworkError.requestFailed(statusCode: 500).localizedDescription)
        XCTAssertEqual(view.threads.map(\.id), ["11"])
        XCTAssertEqual(view.pagination.currentPage, 1)
        await view.goToPage(2)
        XCTAssertEqual(view.threads.map(\.id), ["22"])
        XCTAssertEqual(view.pagination, Pagination(currentPage: 2, totalPages: 3))
        XCTAssertNil(view.error)
        XCTAssertFalse(view.isLoading)
    }

    func testLatestPageOwnsTheRowsErrorAndLoadingIndicator() async {
        for failOldRequest in [true, false] {
            let started = expectation(description: "old page began")
            let pause = PendingMessagePage()
            let current = expectation(description: "new page began")
            let newPage = PendingMessagePage()
            let transport = DeferredMessagePage { path, _ in
                if path == "/mesaj?p=3" {
                    await newPage.wait(current)
                    return inbox("3", page: 3)
                }
                await pause.wait(started)
                if failOldRequest { throw NetworkError.notFound }
                return inbox("2", page: 2)
            }
            let view = MessageListViewModel(messageService: service(transport))
            let oldTask = Task { await view.goToPage(2) }
            await fulfillment(of: [started], timeout: 5)
            let newTask = Task { await view.goToPage(3) }
            await fulfillment(of: [current], timeout: 5)
            await pause.finish()
            await oldTask.value
            XCTAssertTrue(view.isLoading)
            XCTAssertNil(view.error)
            XCTAssertTrue(view.threads.isEmpty)
            await newPage.finish()
            await newTask.value
            XCTAssertEqual(view.threads.map(\.id), ["3"])
            XCTAssertFalse(view.isLoading)
        }
    }

    func testInboxToConversationReplyAndReloadUsesTheSelectedThread() async throws {
        let threadID = "2541826"
        let before = MessagePageFixture.thread([("selam", "incoming")])
        let after = MessagePageFixture.thread([("selam", "incoming"), ("yanıt", "outgoing")])
        let transport = MessageTransportSpy(
            pages: ["/mesaj": inbox(threadID, page: 1)],
            sequences: ["/mesaj/" + threadID: [before, before + MessagePageFixture.replyFormWithThread, after]]
        )
        let api = service(transport)
        let list = MessageListViewModel(messageService: api)
        await list.loadMessages()
        let item = try XCTUnwrap(list.threads.first)
        let thread = MessageThreadViewModel(link: item.link, title: item.username, messageService: api)
        await thread.loadMessages()
        XCTAssertEqual(thread.messages.map(\.contentText), ["selam"])
        XCTAssertEqual(thread.messages.first?.sender, item.username)
        let composer = MessageComposeViewModel(recipient: item.username, subject: "", threadID: item.link, sender: api)
        composer.messageText = "yanıt"
        await composer.send(csrfToken: nil)
        XCTAssertTrue(composer.didSend)
        XCTAssertEqual(composer.sendGeneration, 1)
        XCTAssertEqual(composer.messageText, "")
        XCTAssertEqual(transport.posts.count, 1)
        await thread.loadMessages()
        XCTAssertEqual(thread.messages.map(\.contentText), ["selam", "yanıt"])
        XCTAssertEqual(thread.messages.map(\.direction), [.incoming, .outgoing])
        XCTAssertEqual(thread.messages.last?.sender, "ben")
        XCTAssertEqual(transport.fetched, ["/mesaj", "/mesaj/" + threadID, "/mesaj/" + threadID, "/mesaj/" + threadID])
    }

    func testThreadRefreshKeepsVisibleMessagesOnErrorAndDropsOlderCompletions() async {
        for staleError in [true, false] {
            let began = expectation(description: "earlier refresh began")
            let pause = PendingMessagePage()
            let transport = DeferredMessagePage { _, attempt in
                switch attempt {
                case 1: return MessagePageFixture.thread([("ilk", "incoming")])
                case 2:
                    await pause.wait(began)
                    if staleError { throw NetworkError.notFound }
                    return MessagePageFixture.thread([("eski", "incoming")])
                case 3: throw NetworkError.requestFailed(statusCode: 500)
                default: return MessagePageFixture.thread([("yeni", "incoming")])
                }
            }
            let view = MessageThreadViewModel(link: "25", title: "katılımcı", messageService: service(transport))
            await view.loadMessages()
            let old = Task { await view.loadMessages() }
            await fulfillment(of: [began], timeout: 5)
            await view.loadMessages()
            XCTAssertNotNil(view.error)
            XCTAssertEqual(view.messages.map(\.contentText), ["ilk"])
            await view.loadMessages()
            await pause.finish()
            await old.value
            XCTAssertNil(view.error)
            XCTAssertFalse(view.isLoading)
            XCTAssertEqual(view.messages.map(\.contentText), ["yeni"])
        }
    }
}
