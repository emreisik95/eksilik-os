import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class FeedbackDeliveryTests: XCTestCase {
    func testAcceptedMailHandoffKeepsTheDraftAndAsksForConfirmation() async throws {
        try await deliver(accepted: true)
    }

    func testUnavailableMailAppKeepsTheDraftAndShowsACopyAction() async throws {
        try await deliver(accepted: false)
    }

    private func deliver(accepted: Bool) async throws {
        let original = "  Harita & öneri + 7\nİkinci satır. "
        let owner = FeedbackTestDraft(message: original)
        var requested: [URL] = []
        let open = OpenURLAction { url in
            requested.append(url)
            return accepted ? .handled : .discarded
        }
        let content = FeedbackFallbackScreen(owner: owner, open: open)
        let window = try hostFixtureScreen(content, width: 390)
        try await activateSend(in: window)
        let deadline = ContinuousClock.now + .seconds(3)
        while owner.draft.status == nil, ContinuousClock.now < deadline { await Task.yield() }

        let url = try XCTUnwrap(requested.first)
        XCTAssertEqual(requested.count, 1)
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.scheme, "mailto")
        XCTAssertEqual(components.path, "eksilik@emreisik.dev")
        XCTAssertEqual(components.queryItems, [
            URLQueryItem(name: "subject", value: "ek$ilik • geri bildirim"),
            URLQueryItem(name: "body", value: "Harita & öneri + 7\r\nİkinci satır."),
        ])
        XCTAssertEqual(owner.draft.message, original)
        XCTAssertEqual(owner.draft.status, accepted ? .openedMailApp : .unavailable)
        XCTAssertEqual(allViews(in: window).compactMap { $0 as? UITextView }.first?.text, original)
        let visible = try await fixtureScreenText(window).map(\.text).joined(separator: " ")
        XCTAssertEqual(visible.contains("onayla"), accepted, visible)
        XCTAssertEqual(visible.contains("mesaji kopyala"), !accepted, visible)
    }

    private func activateSend(in window: UIWindow) async throws {
        let deadline = ContinuousClock.now + .seconds(4)
        while ContinuousClock.now < deadline {
            window.layoutIfNeeded()
            let views = allViews(in: window)
            if let trigger = views.compactMap({ $0 as? HostedSelectionButton }).first {
                trigger.sendActions(for: .touchUpInside)
                return
            }
            let items = views.compactMap { ($0 as? UINavigationBar)?.topItem }.flatMap { $0.rightBarButtonItems ?? [] }
            if let item = items.first(where: { button in
                button.accessibilityIdentifier == "feedback.send" || button.title == "E-posta hazırla"
            }) {
                if let action = item.primaryAction {
                    UIButton(primaryAction: action).sendActions(for: .primaryActionTriggered)
                    return
                }
                if let selector = item.action,
                   UIApplication.shared.sendAction(selector, to: item.target, from: item, for: nil) {
                    return
                }
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("FeedbackView did not expose its send action in the navigation bar")
    }

    private func allViews(in view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap { allViews(in: $0) }
    }
}

@MainActor
private final class FeedbackTestDraft: ObservableObject {
    @Published var draft: FeedbackDraft

    init(message: String) {
        draft = FeedbackDraft(message: message)
    }
}

private struct FeedbackFallbackScreen: View {
    @ObservedObject var owner: FeedbackTestDraft
    let open: OpenURLAction

    var body: some View {
        FeedbackView(draft: $owner.draft, canSendMail: { false })
            .buttonStyle(HostedSelectionStyle())
            .environment(\.openURL, open)
    }
}
