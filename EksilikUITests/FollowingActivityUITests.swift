import XCTest

@MainActor
final class FollowingActivityUITests: XCTestCase {
    func testFollowingLinkSwitchesBetweenWrittenAndFavoritedEntries() throws {
        continueAfterFailure = false
        let nonce = String(UUID().uuidString.prefix(8)).lowercased()
        let written = "yazılan kayıt " + nonce
        let favorited = "beğenilen kayıt " + nonce
        let server = try TopicFixtureServer { method, route in
            guard method == "GET" else { return nil }
            let title: String
            switch route.path {
            case "/basliklar/takipentrymobile": title = written
            case "/basliklar/takipfavmobile": title = favorited
            default: return nil
            }
            guard route.queryItems?.contains(URLQueryItem(name: "p", value: "1")) == true else {
                return .html("sayfa bulunamadı", status: "404 Not Found")
            }
            return .html("<ul class='topic-list partial'><li><a href='/entry/623'>"
                         + title + "<div class='detail'>atlas</div></a></li></ul>")
        }
        let app = XCUIApplication()
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = ["-isLoggedIn", "YES", "-username", "atlas", "-homeNavigationStyle", "menuLauncher"]
        addTeardownBlock { server.stop() }
        app.launch()
        if #available(iOS 16.4, *) {
            let agenda = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", server.title)).firstMatch
            XCTAssertTrue(agenda.waitForExistence(timeout: 12), app.debugDescription)
            XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "eksilik://feed?source=takip")))
            XCTAssertTrue(app.navigationBars["takip"].waitForExistence(timeout: 10), app.debugDescription)
        } else {
            let menu = app.buttons["tüm sekmeler"]
            XCTAssertTrue(menu.waitForExistence(timeout: 10))
            app.tapVisibleMenu(menu)
            app.buttons["takip"].tap()
        }
        let writtenRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", written)).firstMatch
        let favoriteRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", favorited)).firstMatch
        XCTAssertTrue(writtenRow.waitForExistence(timeout: 12), app.debugDescription)
        app.buttons["favladıkları"].tap()
        XCTAssertTrue(favoriteRow.waitForExistence(timeout: 12))
        XCTAssertFalse(writtenRow.exists)
        app.buttons["yazdıkları"].tap()
        XCTAssertTrue(writtenRow.waitForExistence(timeout: 6))
        XCTAssertFalse(favoriteRow.exists)
    }
}
