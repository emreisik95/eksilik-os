import Combine
import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class MessageRenderingTests: XCTestCase {
    private let conversation = """
        <section id='message-thread'>
        <article class='incoming' data-message-id='10'>
        <p><a href='/entry/73'>Harbor map</a></p><footer><time>Monday 11:12</time></footer></article>
        <article class='outgoing' data-message-id='11'>
        <p>Map received</p><footer><time>Tuesday 12:24</time></footer></article>
        </section>
        """

    func testConversationRendersLinkTextAndDatesOnTheCorrectSidesAtPhoneAndTabletWidths() async throws {
        for width: CGFloat in [390, 820] {
            let spy = MessageTransportSpy(pages: ["/mesaj/73": conversation])
            let service = MessageService(transport: spy, observePage: { _ in }, currentUsername: { "Local Reader" })
            let model = MessageThreadViewModel(link: "73", title: "Harbor Atlas", messageService: service)
            let composer = MessageComposeViewModel(
                recipient: "Harbor Atlas", subject: "", threadID: "73", sender: service
            )
            let finished = expectation(description: "rendered conversation loaded")
            let subscription = model.$isLoading.dropFirst().filter { !$0 }.prefix(1).sink { _ in finished.fulfill() }
            let host = try hostFixtureScreen(MessageThreadView(viewModel: model, composer: composer), width: width)
            await fulfillment(of: [finished], timeout: 5)
            subscription.cancel()
            let text = try await fixtureScreenText(host)
            let incoming = try XCTUnwrap(text.first { $0.text.contains("harbor map") }, "\(text)")
            let outgoing = try XCTUnwrap(text.first { $0.text.contains("map received") }, "\(text)")
            let monday = try XCTUnwrap(text.first { $0.text.contains("monday") }, "\(text)")
            let tuesday = try XCTUnwrap(text.first { $0.text.contains("tuesday") }, "\(text)")
            XCTAssertGreaterThan(outgoing.box.midX, incoming.box.midX)
            XCTAssertGreaterThan(incoming.box.midY, monday.box.midY)
            XCTAssertGreaterThan(monday.box.midY, outgoing.box.midY)
            XCTAssertGreaterThan(outgoing.box.midY, tuesday.box.midY)
            XCTAssertTrue(text.contains { $0.text.contains("harbor atlas") })
            XCTAssertEqual(spy.fetched, ["/mesaj/73"])
            host.isHidden = true
        }
    }

    func testThreadDistinguishesAnEmptyConversationFromAFailedRequest() async throws {
        for succeeded in [true, false] {
            let pages = succeeded ? ["/mesaj/8": "<section id='message-thread'></section>"] : [:]
            let spy = MessageTransportSpy(pages: pages)
            let service = MessageService(transport: spy, observePage: { _ in }, currentUsername: { nil })
            let model = MessageThreadViewModel(link: "8", title: "Orchard", messageService: service)
            let composer = MessageComposeViewModel(recipient: "Orchard", subject: "", threadID: "8", sender: service)
            let done = expectation(description: "thread request ended")
            let subscription = model.$isLoading.dropFirst().filter { !$0 }.prefix(1).sink { _ in done.fulfill() }
            let host = try hostFixtureScreen(MessageThreadView(viewModel: model, composer: composer), width: 390)
            await fulfillment(of: [done], timeout: 5)
            subscription.cancel()
            let text = try await fixtureScreenText(host)
            XCTAssertEqual(text.contains { $0.text.contains("mesaj bulunamad") }, succeeded, "\(text)")
            XCTAssertEqual(text.contains { $0.text.contains("tekrar dene") }, !succeeded, "\(text)")
            host.isHidden = true
        }
    }

    func testComposeDisplaysLockedRecipientAndUpdatesDraftCounterFromItsEditor() async throws {
        let sender = PausedDraftSender()
        let model = MessageComposeViewModel(recipient: "Forest Atlas", subject: "Field report", sender: sender)
        let host = try hostFixtureScreen(MessageComposeView(viewModel: model), width: 820)
        let initial = try await fixtureScreenText(host)
        XCTAssertTrue(initial.contains { $0.text.contains("forest atlas") }, "\(initial)")
        XCTAssertTrue(initial.contains { $0.text.contains("field report") }, "\(initial)")
        XCTAssertTrue(initial.contains { $0.text.contains("0 karakter") }, "\(initial)")
        XCTAssertFalse(model.canSend)
        let editor = try XCTUnwrap(first(UITextView.self, in: host))
        await edit("Silver pine", in: editor, model: model)
        let ready = try await fixtureScreenText(host)
        XCTAssertTrue(ready.contains { $0.text.contains("silver pine") }, "\(ready)")
        XCTAssertTrue(ready.contains { $0.text.contains("11 karakter") }, "\(ready)")
        XCTAssertTrue(model.canSend)
        XCTAssertFalse(model.isSending)
        let began = expectation(description: "send started")
        let pending = model.$isSending.filter { $0 }.prefix(1).sink { _ in began.fulfill() }
        let send = Task { await model.send(csrfToken: nil) }
        await fulfillment(of: [began], timeout: 5)
        XCTAssertFalse(model.canSend)
        let busy = try await fixtureScreenText(host)
        XCTAssertTrue(busy.contains { $0.text.contains("silver pine") }, "\(busy)")
        XCTAssertFalse(busy.contains { $0.box.midY > 0.8 && $0.text.contains("gonder") }, "\(busy)")
        await sender.finish()
        await send.value
        pending.cancel()
        let delivered = await sender.body
        XCTAssertEqual(delivered, "Silver pine")
        XCTAssertEqual(model.messageText, "")
        XCTAssertFalse(model.canSend)
        XCTAssertTrue(model.didSend)
        host.isHidden = true
    }

    func testUnaddressedComposerAcceptsEditsAndRetainsDraftWhenDeliveryFails() async throws {
        let sender = PausedDraftSender(rejects: true)
        let model = MessageComposeViewModel(recipient: "", subject: "", sender: sender)
        let host = try hostFixtureScreen(MessageComposeView(viewModel: model), width: 390)
        let empty = try await fixtureScreenText(host)
        let recipient = try XCTUnwrap(first(UITextField.self, in: host))
        XCTAssertTrue(recipient.placeholder == L10n.Message.recipientPlaceholder ||
                      empty.contains { $0.text.contains("yazar ad") }, "\(empty)")
        recipient.text = "Winter Atlas"
        recipient.sendActions(for: .editingChanged)
        await Task.yield()
        XCTAssertEqual(model.recipient, "Winter Atlas")
        let body = try XCTUnwrap(first(UITextView.self, in: host))
        await edit("Winter draft", in: body, model: model)
        XCTAssertTrue(model.canSend)
        await model.send(csrfToken: nil)
        XCTAssertFalse(model.didSend)
        XCTAssertEqual(model.messageText, "Winter draft")
        XCTAssertEqual(body.text, "Winter draft")
        XCTAssertNotNil(model.error)
        host.isHidden = true
    }

    private func edit(_ text: String, in editor: UITextView, model: MessageComposeViewModel) async {
        editor.text = text
        editor.delegate?.textViewDidChange?(editor)
        await Task.yield()
        XCTAssertEqual(model.messageText, text)
    }

    private func first<Control: UIView>(_ type: Control.Type, in view: UIView) -> Control? {
        if let control = view as? Control { return control }
        return view.subviews.lazy.compactMap { self.first(type, in: $0) }.first
    }
}

private actor PausedDraftSender: MessageSending {
    private let rejects: Bool
    private var completed = false
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var body: String?

    init(rejects: Bool = false) { self.rejects = rejects }

    func sendMessage(
        recipient: String, subject: String, body: String, threadID: String?, csrfToken: String?
    ) async throws {
        self.body = body
        if rejects { throw MessageSendError.notDelivered }
        if !completed {
            await withCheckedContinuation { continuation = $0 }
        }
    }

    func finish() {
        completed = true
        continuation?.resume()
        continuation = nil
    }
}
