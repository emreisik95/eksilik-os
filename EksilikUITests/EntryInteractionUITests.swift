import XCTest

final class EntryInteractionUITests: XCTestCase {
    @MainActor
    private func openTopic(_ server: TopicFixtureServer, editorEnabled: Bool = false) throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        let baseURL = try server.start()
        app.launchEnvironment["EKSI_BASE_URL"] = baseURL
        app.launchArguments = [
            "-onboardingState", "done",
            "-hasSeenEntryFilterSwipeOnboardingV2", "YES",
            "-isLoggedIn", editorEnabled ? "YES" : "NO",
            "-username", "fixture",
            "-entryLayoutStyle", "classic",
            "-baseURL", baseURL,
        ]
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", server.title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
        row.tap()
        return app
    }

    @MainActor
    func testGuestCanOpenTheReportPageForTheSelectedEntry() throws {
        let request = expectation(description: "Web view requested the selected entry")
        request.assertForOverFulfill = false
        let server = try TopicFixtureServer { method, route in
            guard method == "GET", route.path == "/entry/4321" else { return nil }
            request.fulfill()
            return .html("<main>Rapor sayfası</main>")
        }
        defer { server.stop() }
        let app = try openTopic(server)
        let menu = app.buttons["daha fazla"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        let report = app.buttons["entry'yi bildir"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["yazarı engelle"].exists)
        XCTAssertFalse(app.buttons["mesaj gönder"].exists)
        report.tap()
        XCTAssertTrue(app.navigationBars["entry'yi bildir"].waitForExistence(timeout: 8))
        XCTAssertEqual(XCTWaiter.wait(for: [request], timeout: 8), .completed)
    }

    @MainActor
    func testMessageFromEntryCarriesTheDisplayedAuthorAndEntryNumber() throws {
        let server = try TopicFixtureServer()
        defer { server.stop() }
        let app = try openTopic(server, editorEnabled: true)
        let menu = app.buttons["daha fazla"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        let message = app.buttons["mesaj gönder"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        message.tap()
        XCTAssertTrue(app.navigationBars["yeni mesaj"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["deneme yazarı"].exists)
        XCTAssertTrue(app.staticTexts["#4321"].exists)
        XCTAssertFalse(app.buttons["gönder"].isEnabled)
    }

    @MainActor
    func testSelectingAnotherTopicShowsItsEntriesAndKeepsAWideSidebarAvailable() throws {
        let titles = ["birinci başlık", "ikinci başlık"]
        let server = try TopicFixtureServer { method, route in
            guard method == "GET" else { return nil }
            if route.path == "/basliklar/gundem" {
                let rows = titles.enumerated().map { index, title in
                    "<li><a href='/konu--\(index + 100)'>\(title)<small>1</small></a></li>"
                }
                return .html("<ul class='topic-list partial mobile'>" + rows.joined() + "</ul>")
            }
            guard let index = ["/konu--100", "/konu--101"].firstIndex(of: route.path) else { return nil }
            return .html("""
                <h1 id="title" data-title="\(titles[index])" data-id="\(index + 100)"></h1>
                <ul id="entry-item-list"><li data-author="okur" data-author-id="9">
                <div class="content">Satır \(index)</div>
                <a class="entry-date permalink" href="/entry/\(index + 7001)">01.01.2026</a></li></ul>
                """)
        }
        defer { server.stop() }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = [
            "-onboardingState", "done",
            "-entryLayoutStyle", "classic", "-hasSeenEntryFilterSwipeOnboardingV2", "YES",
        ]
        app.launch()
        let wide = app.windows.firstMatch.frame.width >= 700
        if wide { XCUIDevice.shared.orientation = .landscapeLeft }
        defer { if wide { XCUIDevice.shared.orientation = .portrait } }

        let rows = titles.map { title in
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        }
        XCTAssertTrue(rows[0].waitForExistence(timeout: 15))
        rows[0].tap()
        XCTAssertTrue(app.staticTexts["#7001"].waitForExistence(timeout: 8))
        if wide {
            XCTAssertTrue(rows[1].isHittable, app.debugDescription)
        } else {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        rows[1].tap()
        XCTAssertTrue(app.staticTexts["#7002"].waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertFalse(app.staticTexts["#7001"].isHittable)
        if wide {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "Second topic selected in the iPad sidebar"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    func testPagePickerAndPreviousButtonChangeTheActualReaderPage() throws {
        let server = try TopicFixtureServer(pages: 3)
        defer { server.stop() }
        let app = try openTopic(server)
        let first = app.buttons["3 sayfadan 1. sayfa"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["önceki sayfaya git"].isEnabled)
        first.tap()
        app.buttons["son, 3. sayfa"].tap()
        app.buttons["3. sayfaya git"].tap()
        XCTAssertTrue(app.buttons["3 sayfadan 3. sayfa"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["sonraki sayfaya git"].isEnabled)
        app.buttons["önceki sayfaya git"].tap()
        XCTAssertTrue(app.buttons["3 sayfadan 2. sayfa"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testFormatterInsertsTheChosenMarkupAndCancelKeepsTheDraft() throws {
        let server = try TopicFixtureServer()
        defer { server.stop() }
        let app = try openTopic(server, editorEnabled: true)
        let compose = app.buttons["entry yaz"]
        XCTAssertTrue(compose.waitForExistence(timeout: 8))
        compose.tap()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        var draft = ""
        for (button, value, formatted) in [
            ("başlığa bakınız", "Atlas", "(bkz: Atlas)"),
            ("yazar bağlantısı", "Atlas", "`Atlas`"),
            ("gizli metin", "Atlas", "`:Atlas`"),
            ("spoiler", "Atlas", "--- `spoiler` ---\nAtlas\n--- `spoiler` ---"),
            ("bağlantı", "example.test", "https://example.test"),
        ] {
            app.buttons[button].tap()
            let input = app.descendants(matching: .any).matching(identifier: "entry.format.input").firstMatch
            XCTAssertTrue(input.waitForExistence(timeout: 5))
            let insert = app.buttons["ekle"]
            if draft.isEmpty { XCTAssertFalse(insert.isEnabled) }
            input.typeText(value)
            insert.tap()
            draft += formatted
            let matchesDraft = NSPredicate(format: "value == %@", draft)
            let updated = XCTNSPredicateExpectation(predicate: matchesDraft, object: editor)
            XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        }
        app.buttons["gizli metin"].tap()
        app.buttons["kapat"].tap()
        XCTAssertEqual(editor.value as? String, draft)
    }

    @MainActor
    func testDraftSurvivesLeavingEditorAndClearsAfterLocalSubmission() throws {
        let server = try TopicFixtureServer()
        defer { server.stop() }
        let app = try openTopic(server, editorEnabled: true)
        let compose = app.buttons["entry yaz"]
        XCTAssertTrue(compose.waitForExistence(timeout: 10), app.debugDescription)
        compose.tap()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let text = "taslak 2026"
        editor.tap()
        editor.typeText(text)
        app.buttons["geri"].tap()
        compose.tap()
        XCTAssertEqual(editor.value as? String, text)
        let send = app.buttons["gönder"]
        XCTAssertTrue(send.isEnabled)
        send.tap()
        XCTAssertEqual(XCTWaiter.wait(for: [server.submitted], timeout: 10), .completed)
        XCTAssertTrue(compose.waitForExistence(timeout: 10))
        compose.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String ?? "", "")
        XCTAssertFalse(send.isEnabled)
    }
}
