import XCTest

@MainActor
final class ReadingExperienceUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(_ server: TopicFixtureServer, extraArguments: [String] = []) throws {
        continueAfterFailure = false
        addTeardownBlock { server.stop() }
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = [
            "-onboardingState", "done",
            "-hasSeenEntryFilterSwipeOnboardingV2", "YES",
            "-isLoggedIn", "NO",
        ] + extraArguments
        app.launch()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openTopic(_ server: TopicFixtureServer) {
        let row = topicRow(server)
        XCTAssertTrue(row.waitForExistence(timeout: 30), app.debugDescription)
        row.tap()
    }

    private func topicRow(_ server: TopicFixtureServer) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", server.title)).firstMatch
    }

    /// Three pages with their own entries, long enough to need scrolling.
    private func makePagedServer() throws -> TopicFixtureServer {
        try TopicFixtureServer { method, route in
            guard method == "GET", route.path.hasSuffix("--1234") else { return nil }
            let page = route.queryItems?.first { $0.name == "p" }?.value.flatMap { Int($0) } ?? 1
            let rows = (1...6).map { number in
                """
                <li data-author="deneme yazarı" data-author-id="5"><div class="content">
                sayfa \(page) metin \(number). \(String(repeating: "Okunacak uzun bir cümle. ", count: 8))
                </div><a class="entry-date permalink" href="/entry/\(page * 100 + number)">01.01.2026</a></li>
                """
            }.joined()
            return .html("""
                <h1 id="title" data-title="uzun başlık" data-slug="uzun" data-id="1234"></h1>
                <ul id="entry-item-list">\(rows)</ul>
                <div class="pager" data-currentpage="\(page)" data-pagecount="3"></div>
                """)
        }
    }

    func testPresetCanBeAppliedAndUndone() throws {
        try launch(try TopicFixtureServer(), extraArguments: ["-homeNavigationStyle", "classicBottom"])
        XCTAssertTrue(app.tabBars.buttons.matching(identifier: "ayarlar").firstMatch.waitForExistence(timeout: 30))
        app.tapVisibleMainTab("ayarlar")
        let settingsRow = app.buttons["settings.experience"]
        for _ in 0..<7 where !settingsRow.isHittable { app.swipeUp() }
        settingsRow.tap()

        let preset = app.buttons["experience.sukela"]
        XCTAssertTrue(preset.waitForExistence(timeout: 10), app.debugDescription)
        capture("presets-before")
        preset.tap()
        let undo = app.buttons["experience.undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10))
        capture("presets-applied")
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 10))
    }

    func testReadingSettingsListEveryOption() throws {
        try launch(try TopicFixtureServer(), extraArguments: ["-homeNavigationStyle", "classicBottom"])
        XCTAssertTrue(app.tabBars.buttons.matching(identifier: "ayarlar").firstMatch.waitForExistence(timeout: 30))
        app.tapVisibleMainTab("ayarlar")
        let settingsRow = app.buttons["settings.reading"]
        for _ in 0..<7 where !settingsRow.isHittable { app.swipeUp() }
        settingsRow.tap()
        XCTAssertTrue(app.switches.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        for name in ["kesintisiz akış", "kaldığın yeri öner", "okunanları soluklaştır"] {
            let toggle = app.switches.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(toggle.exists, name)
        }
        capture("reading-settings")
    }

    func testScrollingLoadsTheNextPagesIntoTheSameList() throws {
        let server = try makePagedServer()
        try launch(server, extraArguments: ["-continuousEntryScrolling", "YES", "-offersReadingResume", "NO"])
        openTopic(server)
        let divider = app.staticTexts["sayfa 2"]
        for _ in 0..<12 where !divider.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(divider.isHittable, app.debugDescription)
        capture("continuous-scrolling")
    }

    func testReopeningATopicOffersTheLastPageAndSwipingRevealsSharing() throws {
        let server = try makePagedServer()
        try launch(server, extraArguments: ["-continuousEntryScrolling", "NO", "-offersReadingResume", "YES"])
        openTopic(server)
        let text = NSPredicate(format: "label CONTAINS %@", "sayfa 1 metin 1")
        XCTAssertTrue(app.descendants(matching: .any).matching(text).firstMatch.waitForExistence(timeout: 20))
        let dismiss = app.buttons["öneriyi kapat"]
        if dismiss.exists { dismiss.tap() }
        app.buttons["sonraki sayfaya git"].firstMatch.tap()
        XCTAssertTrue(app.buttons["3 sayfadan 2. sayfa"].waitForExistence(timeout: 20), app.debugDescription)

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(topicRow(server).waitForExistence(timeout: 10))
        XCTAssertEqual(topicRow(server).value as? String, "okundu")
        capture("read-topic")
        openTopic(server)

        let resume = app.buttons["entryList.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 20), app.debugDescription)
        capture("resume-banner")
        resume.tap()
        XCTAssertTrue(app.buttons["3 sayfadan 2. sayfa"].waitForExistence(timeout: 20))
        XCTAssertFalse(resume.exists)

        // The home list stays in the hierarchy behind the topic, so the drag
        // is placed on screen instead of on the first cell found.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.28))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.28))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: 300, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.buttons["paylaş"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["görsel paylaş"].firstMatch.exists)
        capture("entry-swipe")
    }
}

/// The looks taken over from other Ekşi clients, and pictures in messages.
@MainActor
final class ClientLookUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(_ baseURL: String, _ arguments: [String]) {
        continueAfterFailure = false
        app.launchEnvironment["EKSI_BASE_URL"] = baseURL
        app.launchArguments = [
            "-onboardingState", "done",
            "-hasSeenEntryFilterSwipeOnboardingV2", "YES", "-offersReadingResume", "NO",
        ] + arguments
        app.launch()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func makeTopicServer() throws -> TopicFixtureServer {
        try TopicFixtureServer { method, route in
            guard method == "GET" else { return nil }
            switch route.path {
            case "/basliklar/gundem":
                let rows = (1...9).map {
                    "<li><a href='/ornek--\($0)'>örnek başlık \($0)<small>\($0 * 37)</small></a></li>"
                }
                return .html("<ul class='topic-list partial mobile'>\(rows.joined())</ul>")
            case let path where path.hasPrefix("/ornek--"):
                let entries = (1...5).map { number in
                    """
                    <li data-id="\(number)" data-author="yazar \(number)" data-author-id="\(number)"
                        data-favorite-count="\(number * 4)"><div class="content">
                    metin \(number). \(String(repeating: "Okunacak uzun bir cümle. ", count: number * 3))
                    </div><a class="entry-date permalink" href="/entry/\(number)">01.01.2026 10:15</a></li>
                    """
                }
                return .html("""
                    <h1 id="title" data-title="örnek başlık 1" data-slug="ornek" data-id="1"></h1>
                    <ul id="entry-item-list">\(entries.joined())</ul>
                    <div class="pager" data-currentpage="1" data-pagecount="4"></div>
                    """)
            default: return nil
            }
        }
    }

    private func showLook(layout: String, navigation: String, theme: String, list: String) throws {
        let server = try makeTopicServer()
        addTeardownBlock { server.stop() }
        launch(try server.start(), [
            "-isLoggedIn", "NO", "-entryLayoutStyle", layout, "-homeNavigationStyle", navigation,
            "-selectedTheme", theme, "-topicListStyle", list,
        ])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "örnek başlık 1")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), app.debugDescription)
        capture("\(layout)-list")
        row.tap()
        let text = NSPredicate(format: "label CONTAINS %@", "metin 1.")
        XCTAssertTrue(app.descendants(matching: .any).matching(text).firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["daha fazla"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        capture("\(layout)-entries")
    }

    func testOfficialAppLookShowsTopicsAndEntries() throws {
        try showLook(layout: "eksiApp", navigation: "segmentedTop", theme: "1", list: "separated")
    }

    func testSukelaLookShowsTopicsAndEntries() throws {
        try showLook(layout: "sukela", navigation: "classicBottom", theme: "1", list: "striped")
    }

    func testEksiDeckLookShowsTopicsAndEntries() throws {
        try showLook(layout: "eksiDeck", navigation: "classicBottom", theme: "0", list: "plain")
    }

    private static func inbox(pictureURL: String) -> String {
        let threads = [
            ("7", "fotoğraflı", pictureURL),
            ("8", "resimsiz", "//ekstat.com/img/default-profile-picture-dark.svg"),
        ].map { id, nick, avatar in
            """
            <li class="msg-list-item" data-thread-url="/mesaj/\(id)" data-thread-id="\(id)" data-nick="\(nick)">
            <span class="msg-list-avatar-wrap"><img class="msg-list-avatar" src="\(avatar)"></span>
            <p class="msg-list-preview"><a class="msg-list-thread-link" href="/mesaj/\(id)">özet</a></p>
            <time class="msg-list-date">3 aralık</time></li>
            """
        }
        return "<div class='msg-list-page'><ul id='msg-threads'>\(threads.joined())</ul></div>"
    }

    func testMessagesRequestAndShowProfilePictures() throws {
        let requested = expectation(description: "profile picture requested")
        requested.assertForOverFulfill = false
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 80)).pngData { context in
            UIColor.systemOrange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 80, height: 80))
        }
        var baseURL = ""
        let server = try TopicFixtureServer { method, route in
            guard method == "GET" else { return nil }
            switch route.path {
            case "/biri/atlas": return .html("<h1 id='user-profile-title' data-nick='atlas'></h1>")
            case "/mesaj":
                return .html(Self.inbox(pictureURL: "\(baseURL)/profil.png"))
            case "/mesaj/7":
                return .html("""
                    <section id="msg-thread-view"><header class="msg-thread-header">
                    <img class="msg-thread-avatar" src="\(baseURL)/profil.png"></header><div id="msg-thread-body">
                    <div class="msg-row from-them" data-message-id="1"><div class="msg-bubble-text">selam</div></div>
                    <div class="msg-row from-me" data-message-id="2"><div class="msg-bubble-text">merhaba</div></div>
                    </div></section>
                    """)
            case "/profil.png":
                requested.fulfill()
                return .init(status: "200 OK", contentType: "image/png", body: picture)
            default: return nil
            }
        }
        addTeardownBlock { server.stop() }
        baseURL = try server.start()
        launch(baseURL, ["-isLoggedIn", "YES", "-username", "atlas", "-homeNavigationStyle", "classicBottom"])
        app.tapVisibleMainTab("profil")
        let messages = app.buttons["mesajlar"].firstMatch
        XCTAssertTrue(messages.waitForExistence(timeout: 20), app.debugDescription)
        messages.tap()
        let thread = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "fotoğraflı")).firstMatch
        XCTAssertTrue(thread.waitForExistence(timeout: 15), app.debugDescription)
        wait(for: [requested], timeout: 10)
        capture("messages-list")
        thread.tap()
        XCTAssertTrue(app.staticTexts["selam"].waitForExistence(timeout: 15), app.debugDescription)
        capture("messages-thread")
    }
}
