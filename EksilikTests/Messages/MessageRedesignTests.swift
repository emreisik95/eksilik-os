import XCTest
@testable import EksilikApp

/// The `msg-v2` message pages, reduced to what the app reads.
@MainActor
final class MessageRedesignTests: XCTestCase {
    private static let defaultAvatar = "//ekstat.com/img/default-profile-picture-dark.svg"

    private static func item(_ id: String, nick: String, unread: Int = 0, avatar: String = defaultAvatar) -> String {
        """
        <li class="msg-list-item" data-thread-url="/mesaj/\(id)" data-thread-id="\(id)" data-nick="\(nick)"
            data-unread-count="\(unread)">
          <input type="checkbox" class="msg-list-checkbox" name="threadId" value="\(id)" />
          <span class="msg-list-avatar-wrap"><img class="msg-list-avatar" src="\(avatar)" alt="" /></span>
          <div class="msg-list-item-top"><a class="msg-list-nick" href="/biri/x">\(nick)</a></div>
          <p class="msg-list-preview"><a class="msg-list-thread-link" href="/mesaj/\(id)">özet \(id)</a></p>
          <time class="msg-list-date" datetime="2026-12-03T10:15:00">3 aralık</time>
        </li>
        """
    }

    private static func inbox(pinned: String = "", threads: String) -> String {
        """
        <div class="msg-v2"><div class="msg-list-page" data-tab="all">
          <a class="msg-list-tab" href="/mesaj/arsiv">arşiv</a>
          <ul id="msg-pinned-threads" class="msg-list">\(pinned)</ul>
          <ul id="msg-threads" class="msg-list">\(threads)</ul>
          <div class="msg-list-pager"><div class="pager" data-currentpage="1" data-pagecount="30"></div></div>
        </div></div>
        """
    }

    private static let inboxComposer = """
    <form id="msg-send-form" action="/mesaj/yolla" method="post">
      <input type="hidden" name="__RequestVerificationToken" value="new-token" />
      <input type="text" name="To" value="" /><textarea name="Message"></textarea>
    </form>
    """

    private static func row(_ id: String, _ side: String, _ text: String) -> String {
        """
        <div class="msg-day-sep">3 aralık</div>
        <div class="msg-row \(side)" data-message-id="\(id)"><div class="msg-bubble">
          <div class="msg-bubble-text">\(text)</div>
          <div class="msg-bubble-footer"><div class="msg-bubble-time">
            <time datetime="2026-12-03T10:15:00">10:15</time></div></div>
        </div></div>
        """
    }

    private static func thread(_ rows: String, hasOlder: Bool = false) -> String {
        let older = hasOlder ? #"<button id="msg-load-older" data-thread-id="9"></button>"# : ""
        return """
        <section id="msg-thread-view">
          <header class="msg-thread-header">
            <img class="msg-thread-avatar" src="//img.ekstat.com/profiles/a.jpg" />
          </header>
          <div id="msg-thread-body" class="msg-thread-body">\(older)\(rows)</div>
          <div id="msg-thread-search-results" class="msg-thread-body">\(row("1", "from-me", "arama sonucu"))</div>
        </section>
        """
    }

    private func service(_ transport: MessageTransport) -> MessageService {
        MessageService(transport: transport, observePage: { _ in }, currentUsername: { "ben" }, pauseBeforeRecheck: {})
    }

    func testInboxListsPinnedThenOtherThreadsOnce() async throws {
        let html = Self.inbox(
            pinned: Self.item("7", nick: "sabit yazar"),
            threads: Self.item("8", nick: "altere ses", unread: 2) + Self.item("7", nick: "sabit yazar")
        )
        let result = try await service(MessageTransportSpy(pages: ["/mesaj": html])).fetchMessages()

        XCTAssertEqual(result.threads.map(\.link), ["7", "8"])
        XCTAssertEqual(result.threads.map(\.username), ["sabit yazar", "altere ses"])
        XCTAssertEqual(result.threads.map(\.isUnread), [false, true])
        XCTAssertEqual(result.threads.first?.preview, "özet 7")
        XCTAssertEqual(result.threads.first?.date, "3 aralık")
        XCTAssertEqual(result.pagination, Pagination(currentPage: 1, totalPages: 30))
    }

    func testInboxReadsProfilePicturesButNotTheDefaultOne() async throws {
        let html = Self.inbox(
            threads: Self.item("7", nick: "a", avatar: "https://img.ekstat.com/profiles/a.jpg")
                + Self.item("8", nick: "b")
        )
        let result = try await service(MessageTransportSpy(pages: ["/mesaj": html])).fetchMessages()
        XCTAssertEqual(result.threads.map(\.avatarURL), ["https://img.ekstat.com/profiles/a.jpg", nil])
    }

    func testConversationReadsRowsButNotSearchResults() async throws {
        let html = Self.thread(
            Self.row("501", "from-them", "ilk<br>satır &amp; <a class=\"b\" href=\"/entry/1\">bkz</a>")
                + Self.row("502", "from-me", "yanıt")
        )
        let api = service(MessageTransportSpy(pages: ["/mesaj/9": html]))
        let conversation = try await api.fetchThread(id: "9", participant: "altere ses")

        XCTAssertEqual(conversation.messages.map(\.id), ["501", "502"])
        XCTAssertEqual(conversation.messages.map(\.direction), [.incoming, .outgoing])
        XCTAssertEqual(conversation.messages.map(\.sender), ["altere ses", "ben"])
        XCTAssertEqual(conversation.messages.map(\.contentText), ["ilk\nsatır & bkz", "yanıt"])
        XCTAssertEqual(conversation.messages.first?.date, "03.12.2026 10:15")
        XCTAssertNil(conversation.olderThreadID)
    }

    func testOlderMessagesArePrependedUntilTheServerHasNoMore() async {
        let batches = [
            "<p>beklenmeyen</p>",
            #"<div class="msg-older-meta" data-has-more="true"></div>"# + Self.row("502", "from-them", "iki"),
            #"<div class="msg-older-meta" data-has-more="false"></div>"# + Self.row("501", "from-them", "bir"),
        ]
        let transport = MessageTransportSpy(
            pages: ["/mesaj/9": Self.thread(Self.row("503", "from-me", "üç"), hasOlder: true)],
            sequences: ["/message/oldermessages": batches]
        )
        let model = MessageThreadViewModel(link: "9", title: "altere ses", messageService: service(transport))
        await model.loadMessages()
        XCTAssertTrue(model.hasOlderMessages)

        await model.loadOlderMessages()
        XCTAssertNotNil(model.olderError)
        XCTAssertEqual(model.messages.map(\.id), ["503"])

        await model.loadOlderMessages()
        XCTAssertNil(model.olderError)
        XCTAssertTrue(model.hasOlderMessages)
        await model.loadOlderMessages()
        XCTAssertEqual(model.messages.map(\.id), ["501", "502", "503"])
        XCTAssertFalse(model.hasOlderMessages)
        XCTAssertEqual(model.participantAvatarURL, "https://img.ekstat.com/profiles/a.jpg")
        XCTAssertFalse(model.isLoadingOlder)
    }

    func testOlderMessagesRequestIsAjaxWithItsQuery() throws {
        let endpoint = EksiEndpoint.olderMessages(threadID: "9", beforeID: "503")
        let url = try XCTUnwrap(EksiRouter.buildRequest(for: endpoint).url?.absoluteString)
        XCTAssertTrue(url.hasSuffix("/message/oldermessages?threadId=9&beforeId=503"), url)
        XCTAssertFalse(endpoint.omitsAjaxHeader)
    }

    func testUnknownMarkupIsAnErrorWhileAnEmptyPageIsNot() async throws {
        let unknown = "<li class='buddy mobile-only'><a href='/biri/ben' title='ben'>ben</a></li><main>yeni</main>"
        let broken = service(MessageTransportSpy(pages: ["/mesaj": unknown, "/mesaj/9": unknown]))
        do {
            _ = try await broken.fetchMessages()
            XCTFail("an unknown inbox must not look empty")
        } catch {
            guard case NetworkError.decodingFailed = error else { return XCTFail("\(error)") }
        }
        do {
            _ = try await broken.fetchThread(id: "9", participant: "a")
            XCTFail("an unknown conversation must not look empty")
        } catch {
            guard case NetworkError.decodingFailed = error else { return XCTFail("\(error)") }
        }

        let empty = service(MessageTransportSpy(pages: ["/mesaj": Self.inbox(threads: "")]))
        let result = try await empty.fetchMessages()
        XCTAssertTrue(result.threads.isEmpty)
    }

    func testNewMessageUsesTheInboxComposerAndIsConfirmedInTheConversation() async throws {
        let inbox = MessagePageFixture.loggedInNav
            + Self.inbox(threads: Self.item("9", nick: "altere ses")) + Self.inboxComposer
        let transport = MessageTransportSpy(
            pages: ["/mesaj": inbox, "/mesaj/9": Self.thread(Self.row("1", "from-me", "merhaba"))],
            response: ""
        )
        try await service(transport).sendMessage(
            recipient: "altere ses", subject: "", body: "merhaba", threadID: nil, csrfToken: nil
        )

        XCTAssertEqual(transport.posts.map(\.path), ["/mesaj/yolla"])
        XCTAssertEqual(transport.posts.first?.body, ["To": "altere ses", "Message": "merhaba"])
        XCTAssertEqual(transport.posts.first?.token, "new-token")
    }
}
