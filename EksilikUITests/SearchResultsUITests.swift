import XCTest

@MainActor
final class SearchResultsUITests: XCTestCase {
    private let prompt = "başlık, @yazar veya #entry ara..."

    private func launch(_ routes: SearchFixture) throws -> XCUIApplication {
        continueAfterFailure = false
        let server = try TopicFixtureServer(extraRoute: routes.reply)
        let app = XCUIApplication()
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = [
            "-onboardingState", "done",
            "-isLoggedIn", "NO", "-hasSeenEntryFilterSwipeOnboardingV2", "YES",
        ]
        addTeardownBlock { @MainActor in
            app.terminate()
            server.stop()
        }
        app.launch()
        app.tapVisibleMainTab("ara")
        return app
    }

    private func search(_ value: String, in app: XCUIApplication) {
        let field = app.textFields[prompt]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText(value)
    }

    private func result(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testTopicSuggestionOpensTheReaderForTheSelectedTitle() throws {
        let routes = SearchFixture()
        let app = try launch(routes)
        search("se", in: app)
        let topic = result("forest atlas", in: app)
        XCTAssertTrue(topic.waitForExistence(timeout: 10))
        XCTAssertTrue(result("amber finch", in: app).exists)
        app.buttons["vazgeç"].tap()
        topic.tap()
        XCTAssertTrue(app.staticTexts["Selected orchard entry"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(routes.saw(path: "/autocomplete/query", query: "se"))
        XCTAssertTrue(routes.saw(path: "/forest atlas"))
    }

    func testSearchRetryReplacesFailureAndAuthorSuggestionOpensProfile() throws {
        let routes = SearchFixture()
        let app = try launch(routes)
        search("zz", in: app)
        XCTAssertTrue(app.staticTexts["arama tamamlanamadı"].waitForExistence(timeout: 10))
        app.buttons["vazgeç"].tap()
        app.buttons["tekrar dene"].tap()
        let author = result("amber finch", in: app)
        XCTAssertTrue(author.waitForExistence(timeout: 10))
        author.tap()
        XCTAssertTrue(app.staticTexts["Field observer profile"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(routes.count(path: "/autocomplete/query", query: "zz"), 2)
        XCTAssertTrue(routes.saw(path: "/biri/amber finch"))
    }

    func testSubmittingAnEmptySuggestionQueryOpensTheFullLookup() throws {
        let routes = SearchFixture()
        let app = try launch(routes)
        search("rare maps", in: app)
        XCTAssertTrue(app.staticTexts["sonuç bulamadık"].waitForExistence(timeout: 10))
        app.textFields[prompt].typeText("\n")
        XCTAssertTrue(app.staticTexts["Map lookup result"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(routes.saw(path: "/autocomplete/query", query: "rare maps"))
        XCTAssertTrue(routes.saw(path: "/", query: "rare maps"))
    }

    func testDiscoveryChannelOpensItsActualTopicList() throws {
        let routes = SearchFixture()
        let app = try launch(routes)
        let channel = result("Field reports", in: app)
        XCTAssertTrue(channel.waitForExistence(timeout: 10))
        channel.tap()
        XCTAssertTrue(result("Field topic", in: app).waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(routes.saw(path: "/kanallar/m"))
        XCTAssertTrue(routes.saw(path: "/basliklar/kanal/arazi"))
    }
}

private final class SearchFixture {
    private struct Request: Equatable {
        let path: String
        let query: String?
    }

    private let lock = NSLock()
    private var requests = [Request]()

    func count(path: String, query: String? = nil) -> Int {
        lock.withLock { requests.filter { $0 == Request(path: path, query: query) }.count }
    }

    func saw(path: String, query: String? = nil) -> Bool {
        count(path: path, query: query) > 0
    }

    func reply(method: String, route: URLComponents) -> TopicFixtureServer.Reply? {
        guard method == "GET" else { return nil }
        let query = route.queryItems?.first { $0.name == "q" }?.value
        let call = Request(path: route.path, query: query)
        let attempt = lock.withLock {
            requests.append(call)
            return requests.filter { $0 == call }.count
        }
        switch (route.path, query) {
        case ("/autocomplete/query", _):
            return suggestions(for: query, attempt: attempt)
        case ("/forest atlas", nil):
            return entry("Selected orchard entry")
        case ("/", "rare maps"):
            return entry("Map lookup result")
        case ("/biri/amber finch", nil):
            return .html("""
                <h1 id="user-profile-title" data-nick="Amber Finch"></h1>
                <p class="muted">Field observer profile</p><span id="entry-count-total">0</span>
                """)
        case ("/son-entryleri", nil):
            return .html("<ul id='entry-item-list'></ul>")
        case ("/kanallar/m", nil):
            return .html("""
                <ul id="channel-follow-list"><li><h3><a class="index-link" href="/basliklar/m/kanal/arazi"
                title="Field reports">#arazi</a></h3></li></ul>
                """)
        case ("/basliklar/kanal/arazi", nil):
            return .html("<ul class='topic-list partial mobile'><li><a href='/field--42'>Field topic</a></li></ul>")
        default:
            return nil
        }
    }

    private func suggestions(for query: String?, attempt: Int) -> TopicFixtureServer.Reply {
        if query == "zz", attempt == 1 {
            return .html("simulated failure", status: "500 Internal Server Error")
        }
        let body = query == "se" || query == "zz"
            ? #"{"Titles":["forest atlas"],"Nicks":["amber finch"]}"#
            : #"{"Titles":[],"Nicks":[]}"#
        return .init(status: "200 OK", contentType: "application/json", body: Data(body.utf8))
    }

    private func entry(_ title: String) -> TopicFixtureServer.Reply {
        .html("""
            <h1 id="title" data-title="\(title)" data-slug="map--42" data-id="42"></h1>
            <ul id="entry-item-list"><li data-author="guest" data-author-id="7">
            <div class="content">Cartographer notes</div>
            <a class="entry-date permalink" href="/entry/42">01.01.2026</a></li></ul>
            """)
    }
}
