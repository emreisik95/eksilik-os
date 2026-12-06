import WebKit
import XCTest
@testable import EksilikApp

final class CookiePersistenceTests: XCTestCase {
    private struct Fixture {
        let cookies: CookiePersistence
        let storage: HTTPCookieStorage
        let defaults: UserDefaults
        let key: String
    }

    private func fixture(host: String = "eksisozluk.com") throws -> Fixture {
        let key = "CookiePersistenceTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        let storage = try XCTUnwrap(URLSessionConfiguration.ephemeral.httpCookieStorage)
        addTeardownBlock {
            KeychainHelper.delete(key: key)
            defaults.removePersistentDomain(forName: key)
        }
        let siteURL = try XCTUnwrap(URL(string: "https://" + host))
        let cookies = CookiePersistence(siteURL: siteURL, storage: storage, defaults: defaults, key: key)
        return Fixture(cookies: cookies, storage: storage, defaults: defaults, key: key)
    }

    private func cookie(_ name: String, domain: String = ".eksisozluk.com", path: String = "/") throws -> HTTPCookie {
        try XCTUnwrap(HTTPCookie(properties: [
            .domain: domain, .path: path, .name: name, .value: "sample",
            .secure: "TRUE", HTTPCookiePropertyKey("HttpOnly"): "TRUE",
            .expires: Date(timeIntervalSince1970: 2_524_608_000),
        ]))
    }

    func testOnlySiteAndSubdomainCookiesAreMirroredAndClearanceStaysInBrowser() throws {
        let store = try fixture().cookies
        XCTAssertTrue(store.shouldMirror(try cookie("session")))
        XCTAssertTrue(store.shouldMirror(try cookie("session", domain: "www.eksisozluk.com")))
        XCTAssertFalse(store.shouldMirror(try cookie("cf_clearance")))
        XCTAssertFalse(store.shouldMirror(try cookie("session", domain: "example.org")))
        XCTAssertFalse(store.shouldMirror(try cookie("session", domain: "noteksisozluk.com")))
    }

    func testCustomServerCookiesUseTheSelectedHostAndAreClearedOnLogout() throws {
        let scope = try fixture(host: "reader.example.org")
        let session = try cookie("a", domain: "reader.example.org")
        let unrelated = try cookie("other", domain: "eksisozluk.com")
        scope.storage.setCookie(unrelated)
        scope.cookies.saveBrowserCookies([session])
        XCTAssertTrue(scope.cookies.hasAuthCookies)
        scope.cookies.clear()
        XCTAssertEqual(scope.storage.cookies?.map(\.name), [unrelated.name])
    }

    func testSavingAndRestoringSessionPreservesPrivacyFlagsExpiryAndLogoutScope() throws {
        let scope = try fixture()
        let session = try cookie(".AspNetCore.Cookies")
        let unrelated = try cookie("other", domain: "noteksisozluk.com")
        scope.storage.setCookie(unrelated)
        scope.cookies.saveBrowserCookies([
            session, try cookie("cf_clearance"), try cookie("unused", domain: "example.org"),
        ])
        XCTAssertEqual(Set((scope.storage.cookies ?? []).map(\.name)), [session.name, unrelated.name])
        XCTAssertTrue(scope.cookies.hasAuthCookies)
        scope.storage.deleteCookie(session)
        XCTAssertFalse(scope.cookies.hasAuthCookies)
        scope.cookies.restore()
        let restored = try XCTUnwrap(scope.storage.cookies?.first { $0.name == session.name })
        XCTAssertEqual(restored.value, session.value)
        XCTAssertEqual(restored.domain, session.domain)
        XCTAssertEqual(restored.path, session.path)
        XCTAssertEqual(restored.expiresDate, session.expiresDate)
        XCTAssertTrue(restored.isSecure)
        XCTAssertTrue(restored.isHTTPOnly)
        scope.cookies.clear()
        XCTAssertEqual(scope.storage.cookies?.map(\.name), [unrelated.name])
        scope.cookies.restore()
        XCTAssertFalse(scope.cookies.hasAuthCookies)
    }

    func testLegacyDefaultsMigrateOnceAndCorruptDataDoesNotCreateSessions() throws {
        let scope = try fixture()
        let records = [
            ["name": "a", "value": "legacy", "domain": ".eksisozluk.com", "path": "/", "httpOnly": "1"],
            ["name": "cf_clearance", "value": "unused"],
            ["name": "unrelated", "value": "unused", "domain": "example.org"],
        ]
        scope.defaults.set(try JSONEncoder().encode(records), forKey: scope.key)
        scope.cookies.restore()
        XCTAssertNil(scope.defaults.data(forKey: scope.key))
        let legacy = try XCTUnwrap(scope.storage.cookies?.first)
        XCTAssertEqual(legacy.name, "a")
        XCTAssertTrue(legacy.isHTTPOnly)
        XCTAssertTrue(scope.cookies.hasAuthCookies)
        scope.storage.deleteCookie(legacy)
        scope.cookies.restore()
        XCTAssertEqual(scope.storage.cookies?.map(\.value), ["legacy"])
        scope.cookies.clear()
        scope.defaults.set(Data("bad json".utf8), forKey: scope.key)
        scope.cookies.restore()
        XCTAssertFalse(scope.cookies.hasAuthCookies)
        XCTAssertTrue((scope.storage.cookies ?? []).isEmpty)
    }

    @MainActor
    func testRemovingOneBrowserCookiePreservesSameNameAtOtherHostsAndPathsAfterRestore() async throws {
        let host = "reader.example.test"
        let scope = try fixture(host: host)
        let browser = WKWebsiteDataStore.nonPersistent()
        let deleted = try cookie("a", domain: host)
        let nested = try cookie("a", domain: host, path: "/notebook")
        let child = try cookie("a", domain: "archive." + host)
        let unrelated = try cookie("a", domain: "other.example.test")
        scope.storage.setCookie(unrelated)
        for item in [deleted, nested, child] { await browser.httpCookieStore.setCookie(item) }
        await scope.cookies.syncFromWebView(in: browser)
        XCTAssertTrue(scope.cookies.hasAuthCookies)
        await browser.httpCookieStore.deleteCookie(deleted)
        await scope.cookies.syncFromWebView(in: browser)
        XCTAssertFalse(scope.cookies.hasAuthCookies)

        for item in [nested, child] { scope.storage.deleteCookie(item) }
        scope.cookies.restore()
        let restored = (scope.storage.cookies ?? []).map { $0.domain + $0.path }
        XCTAssertEqual(Set(restored), Set([nested, child, unrelated].map { $0.domain + $0.path }))
        let reopened = WKWebsiteDataStore.nonPersistent()
        await scope.cookies.injectIntoWebView(in: reopened)
        let injected = await reopened.httpCookieStore.allCookies()
        XCTAssertEqual(Set(injected.map { $0.domain + $0.path }), Set([nested, child].map { $0.domain + $0.path }))
    }

    func testDeletingCurrentSitesSessionDoesNotDeleteAnotherConfiguredOriginsSavedSession() throws {
        let host = "reader.example.test"
        let scope = try fixture(host: host)
        let otherURL = try XCTUnwrap(URL(string: "https://another.example.test"))
        let other = CookiePersistence(
            siteURL: otherURL, storage: scope.storage, defaults: scope.defaults, key: scope.key
        )
        let saved = try cookie("a", domain: "another.example.test")
        other.saveBrowserCookies([saved])
        scope.cookies.saveBrowserCookies([try cookie("a", domain: host)])
        scope.cookies.saveBrowserCookies([])
        scope.storage.deleteCookie(saved)
        scope.cookies.restore()
        XCTAssertFalse(scope.cookies.hasAuthCookies)
        XCTAssertFalse(other.hasAuthCookies)
        other.restore()
        XCTAssertTrue(other.hasAuthCookies)
    }

    @MainActor
    func testEmptyBrowserSnapshotErasesBothCredentialCopiesAndCannotRestoreTheFormerSession() async throws {
        let scope = try fixture(host: "reader.example.test")
        let source = try cookie("a", domain: "reader.example.test")
        scope.cookies.saveBrowserCookies([source])
        let previous = try XCTUnwrap(KeychainHelper.get(key: scope.key))
        scope.defaults.set(try XCTUnwrap(Data(base64Encoded: previous)), forKey: scope.key)
        await scope.cookies.syncFromWebView(in: .nonPersistent())
        XCTAssertFalse(scope.cookies.hasAuthCookies)
        XCTAssertNil(KeychainHelper.get(key: scope.key))
        XCTAssertNil(scope.defaults.data(forKey: scope.key))
        scope.cookies.restore()
        XCTAssertTrue((scope.storage.cookies ?? []).isEmpty)
    }

    @MainActor
    func testWebKitSyncInjectionAndLogoutRespectSiteBoundaries() async throws {
        let scope = try fixture()
        let browser = WKWebsiteDataStore.nonPersistent()
        let store = browser.httpCookieStore
        let source = try cookie("a")
        for item in [source, try cookie("cf_clearance"), try cookie("reader", domain: "noteksisozluk.com")] {
            await store.setCookie(item)
        }
        await scope.cookies.syncFromWebView(in: browser)
        XCTAssertEqual(scope.storage.cookies?.map(\.name), ["a"])
        await store.deleteCookie(source)
        await scope.cookies.injectIntoWebView(in: browser)
        let injected = await store.allCookies()
        XCTAssertTrue(try XCTUnwrap(injected.first { $0.name == "a" }).isHTTPOnly)
        await scope.cookies.clearWebViewCookies(in: browser)
        let remaining = await store.allCookies()
        XCTAssertEqual(remaining.map(\.name), ["reader"])
    }
}
