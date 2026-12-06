import XCTest

final class EntryInteractionUITests: XCTestCase {
    @MainActor
    private func openTopic(_ server: TopicFixtureServer, editorEnabled: Bool = false) throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = [
            "-hasSeenEntryFilterSwipeOnboardingV2", "YES",
            "-isLoggedIn", editorEnabled ? "YES" : "NO",
            "-username", "fixture",
        ]
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", server.title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
        row.tap()
        return app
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
