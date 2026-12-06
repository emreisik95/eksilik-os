import MessageUI
import XCTest
@testable import EksilikApp

final class FeedbackEmailTests: XCTestCase {
    func testDraftRequiresVisibleContentAndPreservesParagraphs() throws {
        for blank in ["", "   ", "\n\t\u{00A0}"] {
            XCTAssertNil(FeedbackEmail(message: blank))
        }
        let email = try XCTUnwrap(FeedbackEmail(message: "  Merhaba,\n\nönerim şu. ✉️ \n"))
        XCTAssertEqual(email.body, "Merhaba,\n\nönerim şu. ✉️")
    }

    func testMailtoDeliversPlainTextToOnlyTheConfiguredRecipient() throws {
        let body = "Çığ & konu? #ara + %20\ncc=another@example.test\rSon"
        let email = try XCTUnwrap(FeedbackEmail(message: body))
        let url = try XCTUnwrap(email.mailtoURL)
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.scheme, "mailto")
        XCTAssertEqual(parts.path, "eksilik@emreisik.dev")
        XCTAssertNil(parts.fragment)
        XCTAssertEqual(parts.queryItems, [
            URLQueryItem(name: "subject", value: FeedbackEmail.subject),
            URLQueryItem(name: "body", value: "Çığ & konu? #ara + %20\r\ncc=another@example.test\r\nSon"),
        ])
        XCTAssertFalse(url.absoluteString.contains("+"))
    }

    func testOnlyNativeMailAcceptanceClearsTheDraft() {
        var draft = FeedbackDraft(message: "Görüşlerim")
        draft.finish(.saved)
        XCTAssertEqual(draft.status, .saved)
        XCTAssertEqual(draft.message, "Görüşlerim")
        draft.finish(.failed)
        XCTAssertEqual(draft.status, .failed)
        XCTAssertEqual(draft.message, "Görüşlerim")
        draft.finish(.cancelled)
        XCTAssertNil(draft.status)
        XCTAssertEqual(draft.message, "Görüşlerim")
        draft.status = .openedMailApp
        XCTAssertEqual(draft.message, "Görüşlerim")
        draft.finish(.queued)
        XCTAssertEqual(draft.status, .queued)
        XCTAssertEqual(draft.message, "")
        draft.message = "Yeni mesaj"
        XCTAssertNil(draft.status)
    }

    func testMailResultsDistinguishHandoffSavedCancelledAndFailure() {
        XCTAssertEqual(FeedbackMailOutcome(result: .sent, error: nil), .queued)
        XCTAssertEqual(FeedbackMailOutcome(result: .saved, error: nil), .saved)
        XCTAssertEqual(FeedbackMailOutcome(result: .cancelled, error: nil), .cancelled)
        XCTAssertEqual(FeedbackMailOutcome(result: .failed, error: nil), .failed)
        XCTAssertEqual(FeedbackMailOutcome(result: .sent, error: URLError(.notConnectedToInternet)), .failed)
    }
}
