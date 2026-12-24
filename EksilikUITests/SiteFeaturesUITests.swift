import XCTest

/// Statistics, badges, the unread light and editing, against a local copy of the pages.
@MainActor
final class SiteFeaturesUITests: XCTestCase {
    func testStatisticsLeadFromSearchToAnAuthor() throws {
        let app = try launch(tab: "ara")
        let entrance = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "istatistikler")).firstMatch
        XCTAssertTrue(entrance.waitForExistence(timeout: 10))
        entrance.tap()
        let list = app.buttons["geçen haftanın yazarları"]
        XCTAssertTrue(list.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["yazarlar"].exists)
        list.tap()
        let author = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "birch")).firstMatch
        XCTAssertTrue(author.waitForExistence(timeout: 15))
        XCTAssertTrue(author.label.contains("1.204"), author.label)
        keepScreenshot(of: app, named: "statistics")
        author.tap()
        XCTAssertTrue(app.staticTexts["Birch field notes"].waitForExistence(timeout: 15))
    }

    func testProfileShowsBadgesAndTheEventsTabIsMarked() throws {
        let app = try launch(tab: "profil")
        XCTAssertTrue(app.staticTexts["Orchard ledger"].waitForExistence(timeout: 15))
        let events = app.tabBars.buttons["olay"]
        XCTAssertTrue(events.waitForExistence(timeout: 5))
        let marked = expectation(for: NSPredicate(format: "value CONTAINS '1'"), evaluatedWith: events)
        wait(for: [marked], timeout: 15)

        app.buttons["rozetler"].firstMatch.tap()
        let badge = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "kaşif", "yeni başlık açtı")
        ).firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 15))
        keepScreenshot(of: app, named: "badges")
    }

    func testOpeningTheEventsTabListsTheNewsAndTurnsItsMarkOff() throws {
        let app = try launch(tab: "profil")
        let events = app.tabBars.buttons["olay"]
        XCTAssertTrue(events.waitForExistence(timeout: 15))
        let marked = expectation(for: NSPredicate(format: "value CONTAINS '1'"), evaluatedWith: events)
        wait(for: [marked], timeout: 15)

        app.tapVisibleMainTab("olay")
        let topic = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Harvest notes")
        ).firstMatch
        XCTAssertTrue(topic.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["events.alerts"].exists)
        let unmarked = expectation(for: NSPredicate(format: "NOT (value CONTAINS '1')"), evaluatedWith: events)
        wait(for: [unmarked], timeout: 15)
        keepScreenshot(of: app, named: "events")
    }

    func testEditingAnOwnEntrySavesAndShowsTheNewText() throws {
        let app = try launch(tab: "profil")
        XCTAssertTrue(app.staticTexts["Orchard ledger"].waitForExistence(timeout: 15))
        let edit = app.buttons["düzelt"].firstMatch
        for _ in 0..<4 where !(edit.exists && edit.isHittable) { app.swipeUp() }
        XCTAssertTrue(edit.isHittable)
        keepScreenshot(of: app, named: "own-entry")
        edit.tap()

        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        let loaded = expectation(for: NSPredicate(format: "value CONTAINS 'First version'"), evaluatedWith: editor)
        wait(for: [loaded], timeout: 15)
        let save = app.buttons["kaydet"]
        XCTAssertFalse(save.isEnabled)
        editor.typeText(" more")
        XCTAssertTrue(app.buttons["aslına dön"].waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        keepScreenshot(of: app, named: "edit")
        save.tap()
        let updated = app.textViews.matching(NSPredicate(format: "value CONTAINS 'Second version'")).firstMatch
        XCTAssertTrue(updated.waitForExistence(timeout: 15))
    }

    private func launch(tab: String) throws -> XCUIApplication {
        continueAfterFailure = false
        let fixture = SiteFeaturesFixture()
        let server = try TopicFixtureServer(extraRoute: fixture.reply)
        let app = XCUIApplication()
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = [
            "-onboardingState", "done",
            "-homeNavigationStyle", "classicBottom", "-isLoggedIn", "YES", "-username", "atlas",
        ]
        addTeardownBlock { @MainActor in
            app.terminate()
            server.stop()
        }
        app.launch()
        app.tapVisibleMainTab(tab)
        return app
    }

    private func keepScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private final class SiteFeaturesFixture {
    private var isEdited = false
    private var hasSeenEvents = false

    // TopicFixtureServer dispatches requests serially on its listener queue.
    func reply(_ method: String, _ route: URLComponents) -> TopicFixtureServer.Reply? {
        if method == "POST" { return save(to: route.path) }
        switch route.path {
        case "/top/led":
            let body = Data(#"{"HasMessages":false,"HasEvents":\#(!hasSeenEvents),"HasTrash":false}"#.utf8)
            return .init(status: "200 OK", contentType: "application/json", body: body)
        case "/basliklar/olay":
            hasSeenEvents = true
            return .html("""
                <ul class="topic-list partial mobile">
                <li><a href="/harvest-notes--12">Harvest notes<small>3</small></a></li></ul>
                """)
        case "/istatistik", "/istatistik/hafta": return statistics(route.path)
        case "/biri/atlas": return profile("atlas", about: "Orchard ledger")
        case "/biri/birch": return profile("birch", about: "Birch field notes")
        case "/rozetler/atlas":
            return .html("""
                <div id="badges-container"><ul id="user-badges"><li class="badge-item">
                <a class="user-profile-badge-item" data-id="7" data-name="kaşif" data-title="yeni başlık açtı"></a>
                <p>kaşif</p></li></ul></div>
                """)
        case "/son-entryleri", "/entry/101": return .html(entry)
        case "/entry/duzelt/101":
            return .html("""
                <form class="editform"><input name="__RequestVerificationToken" value="local">
                <input name="Title" value="Spring record"><input name="Id" value="101">
                <input name="ReturnUrl" value="/entry/101"><input name="InputStartTime" value="now">
                <textarea name="Content">First version</textarea></form>
                """)
        default: return nil
        }
    }

    private func statistics(_ path: String) -> TopicFixtureServer.Reply {
        guard path == "/istatistik/hafta" else {
            return .html("""
                <div id="content-body"><h3>yazarlar</h3><ul class="index-list">
                <li><a href="/istatistik/hafta">geçen haftanın yazarları »</a></li></ul></div>
                """)
        }
        return .html("""
            <div id="content-body"><h1>geçen haftanın yazarları</h1><p>her pazartesi yenilenir</p>
            <ol class="stats topic-list"><li><a href="/biri/birch"><span class="caption">birch</span>
            <span class="value">1.204</span></a></li></ol></div>
            """)
    }

    private func save(to path: String) -> TopicFixtureServer.Reply? {
        guard path == "/entry/duzelt/101" else { return nil }
        isEdited = true
        return .html("kaydedildi")
    }

    private func profile(_ nick: String, about: String) -> TopicFixtureServer.Reply {
        .html("<h1 id='user-profile-title' data-nick='\(nick)'></h1><p class='muted'>\(about)</p>")
    }

    private var entry: String {
        """
        <h1 id="title" data-title="Spring record" data-slug="spring-record" data-id="9"></h1>
        <ul id="entry-item-list"><li data-author="atlas" data-author-id="7" data-likecount="12"
        data-flags="share edit deleteself"><div class="content">\(isEdited ? "Second" : "First") version</div>
        <a class="entry-date permalink" href="/entry/101">2020</a></li></ul>
        """
    }
}
