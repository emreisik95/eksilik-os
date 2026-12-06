import XCTest
@testable import EksilikApp

@MainActor
final class SessionLifecycleTests: XCTestCase {
    private func isolatedDefaults() throws -> UserDefaults {
        let suite = "SessionLifecycleTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    func testArticleWithoutAccountNavigationRetainsSessionUntilExplicitLogoutPage() throws {
        let defaults = try isolatedDefaults()
        var cleanups = 0
        let session = SessionManager(defaults: defaults, clearLocalData: { cleanups += 1 })
        let account = """
            <li class="buddy mobile-only"><a href="/biri/ay">ay</a></li>
            <li class="messages mobile-only"><a><svg class="green"></svg></a></li>
            <input name="__RequestVerificationToken" value="local">
            """
        session.updateFromHTML(account)
        XCTAssertTrue(session.isLoggedIn)
        XCTAssertTrue(session.hasUnreadMessages)
        XCTAssertTrue(session.isPaidMember)
        session.updateProfileIdentity(username: " ay ", avatarURL: " https://example.test/ay.png ")
        session.updateProfileIdentity(username: "başkası", avatarURL: nil)
        session.updateFromHTML("<p>yalnızca içerik</p>")
        XCTAssertEqual(session.csrfToken, "local")
        XCTAssertEqual(session.username, "ay")
        XCTAssertEqual(session.profileAvatarURL, "https://example.test/ay.png")
        let restored = SessionManager(defaults: defaults, clearLocalData: {})
        XCTAssertTrue(restored.isLoggedIn && restored.isPaidMember)
        XCTAssertEqual(restored.profileAvatarURL, session.profileAvatarURL)
        session.updateFromHTML("<a id='top-login-link'>giriş</a>")
        XCTAssertFalse(session.isLoggedIn || session.hasUnreadMessages || session.isPaidMember)
        XCTAssertNil(session.username)
        XCTAssertNil(session.csrfToken)
        XCTAssertNil(session.profileAvatarURL)
        XCTAssertEqual(cleanups, 1)
        let guest = SessionManager(defaults: defaults, clearLocalData: {})
        XCTAssertFalse(guest.isLoggedIn)
        XCTAssertNil(guest.username)
    }

    func testIdentityChangeClearsPreviousAvatarAndExplicitLogoutWorksWithNetworkFailure() async throws {
        let defaults = try isolatedDefaults()
        let request = expectation(description: "attempted server logout")
        let transport = URLSession(configuration: .ephemeral)
        defer { transport.invalidateAndCancel() }
        let client = HTTPClient(session: transport) { outbound in
            XCTAssertEqual(outbound.url?.path, EksiEndpoint.logout.path)
            request.fulfill()
            return BrowserFetchResponse(data: Data(), statusCode: 500, headers: [:])
        }
        var cleanups = 0
        let session = SessionManager(defaults: defaults, client: client, clearLocalData: { cleanups += 1 })
        session.onLoginSuccess(username: "ay")
        session.updateProfileIdentity(username: "ay", avatarURL: "https://example.test/a")
        session.onLoginSuccess(username: "gün")
        XCTAssertNil(session.profileAvatarURL)
        session.updateProfileIdentity(username: "gün", avatarURL: " ")
        XCTAssertNil(defaults.object(forKey: "profileAvatarURL"))
        session.logout()
        XCTAssertFalse(session.isLoggedIn)
        XCTAssertNil(session.username)
        XCTAssertEqual(cleanups, 1)
        await fulfillment(of: [request], timeout: 3)
    }
}
