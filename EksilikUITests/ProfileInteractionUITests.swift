import XCTest

@MainActor
final class ProfileInteractionUITests: XCTestCase {
    func testRetryLoadsTheProfileAndFiltersReplaceTheVisibleEntries() throws {
        let app = try launchProfile(failFirst: "/biri/atlas")
        let failure = app.staticTexts["bir hata oluştu (kod: 500)"]
        XCTAssertTrue(failure.waitForExistence(timeout: 15))
        app.buttons["tekrar dene"].tap()
        XCTAssertTrue(app.staticTexts["Orchard ledger"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Spring record"].waitForExistence(timeout: 10))

        app.buttons["favoriler"].tap()
        XCTAssertTrue(app.buttons["Autumn favorite"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Spring record"].exists)
        app.buttons["istatistikler"].tap()
        app.buttons["en çok favorilenenler"].tap()
        XCTAssertTrue(app.buttons["Winter record"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Autumn favorite"].exists)
        app.buttons["görseller"].tap()
        XCTAssertTrue(app.staticTexts["entry bulunamadı"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Winter record"].exists)

        app.buttons["mesajlar"].tap()
        XCTAssertTrue(app.staticTexts["mesaj bulunamadı"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["yeni mesaj"].exists)
    }

    func testFollowerListRecoversAndOpensTheSelectedPersonsProfile() throws {
        let app = try launchProfile(failFirst: "/follower")
        let followerCount = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "takipçi")).firstMatch
        XCTAssertTrue(followerCount.waitForExistence(timeout: 15))
        followerCount.tap()
        XCTAssertTrue(app.staticTexts["bir hata oluştu (kod: 500)"].waitForExistence(timeout: 10))
        app.buttons["tekrar dene"].tap()
        let person = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "birch")).firstMatch
        XCTAssertTrue(person.waitForExistence(timeout: 10))
        XCTAssertTrue(person.label.contains("seni takip ediyor"))
        person.tap()
        XCTAssertTrue(app.staticTexts["Birch field notes"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["entry bulunamadı"].waitForExistence(timeout: 8))
    }

    private func launchProfile(failFirst path: String) throws -> XCUIApplication {
        continueAfterFailure = false
        let fixture = ProfilePageFixture(failFirst: path)
        let server = try TopicFixtureServer(extraRoute: fixture.reply)
        let app = XCUIApplication()
        let localURL = try server.start()
        app.launchEnvironment["EKSI_BASE_URL"] = localURL
        app.launchArguments = [
            "-onboardingState", "done",
            "-homeNavigationStyle", "classicBottom", "-isLoggedIn", "YES", "-username", "atlas",
        ]
        addTeardownBlock { @MainActor in
            app.terminate()
            server.stop()
        }
        app.launch()
        app.tapVisibleMainTab("profil")
        return app
    }
}

private final class ProfilePageFixture {
    private let failurePath: String
    private var servedFailure = false

    init(failFirst path: String) {
        failurePath = path
    }

    // TopicFixtureServer dispatches requests serially on its listener queue.
    func reply(_ method: String, _ route: URLComponents) -> TopicFixtureServer.Reply? {
        guard method == "GET" else { return nil }
        if route.path == failurePath && !servedFailure {
            servedFailure = true
            return .html("<p>fixture unavailable</p>", status: "500 Internal Server Error")
        }
        if route.path == "/follower" {
            let isFirstPage = route.queryItems?.contains { $0.name == "pageIndex" && $0.value == "1" } == true
            let list = isFirstPage ? #"[{"Nick": {"Value": "birch"}, "IsFollowCurrentUser": true}]"# : "[]"
            return .init(status: "200 OK", contentType: "application/json", body: Data(list.utf8))
        }
        if let nick = route.queryItems?.first(where: { $0.name == "nick" })?.value {
            return entries(path: route.path, nick: nick)
        }
        switch route.path {
        case "/biri/atlas":
            return .html("""
                <h1 id="user-profile-title" data-nick="atlas"></h1><p class="muted">Orchard ledger</p>
                <a href="/takipci/atlas"><span id="user-follower-count">1</span></a>
                """)
        case "/biri/birch":
            return .html("<h1 id='user-profile-title' data-nick='birch'></h1><p class='muted'>Birch field notes</p>")
        case "/mesaj": return .html("<div class='msg-list-page'><ul id='msg-threads'></ul></div>")
        default: return nil
        }
    }

    private func entries(path: String, nick: String) -> TopicFixtureServer.Reply? {
        switch (path, nick) {
        case ("/son-entryleri", "atlas"): return entry(title: "Spring record", id: 101)
        case ("/favori-entryleri", "atlas"): return entry(title: "Autumn favorite", id: 102)
        case ("/en-cok-favorilenen-entryleri", "atlas"): return entry(title: "Winter record", id: 103)
        case ("/gorselleri", "atlas"), ("/son-entryleri", "birch"): return .html("<ul id='entry-item-list'></ul>")
        default: return nil
        }
    }

    private func entry(title: String, id: Int) -> TopicFixtureServer.Reply {
        .html("""
            <h1 id="title" data-title="\(title)" data-slug="orchard--\(id)"></h1>
            <ul id="entry-item-list"><li data-author="atlas" data-author-id="7">
            <div class="content">Archive note \(id)</div>
            <a class="entry-date permalink" href="/entry/\(id)">2020</a></li></ul>
            """)
    }
}
