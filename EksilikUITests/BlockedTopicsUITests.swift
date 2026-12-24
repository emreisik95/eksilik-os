import XCTest

final class BlockedTopicsUITests: XCTestCase {
    @MainActor
    private func openFilters(in app: XCUIApplication) throws {
        app.launchArguments = ["-onboardingState", "done"]
        app.launchEnvironment["EKSI_BASE_URL"] = "http://127.0.0.1:1"
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["ayarlar"].firstMatch.waitForExistence(timeout: 20))
        app.tapVisibleMainTab("ayarlar")
        let filters = app.buttons["settings.blockedTopics"]
        for _ in 0..<5 where !filters.isHittable {
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(filters.isHittable)
        filters.tap()
    }

    @MainActor
    private func removeAfterTest(_ pattern: String, in app: XCUIApplication) {
        addTeardownBlock { @MainActor in
            app.terminate()
            try self.openFilters(in: app)
            let cell = app.cells.containing(.switch, identifier: pattern).firstMatch
            for _ in 0..<6 where !cell.isHittable { app.swipeUp() }
            guard cell.isHittable else {
                return XCTFail("Could not locate the test-created filter row: " + pattern)
            }
            cell.swipeLeft()
            let remove = app.buttons.matching(NSPredicate(format: "label IN[c] %@", ["Delete", "Sil"])).firstMatch
            if remove.waitForExistence(timeout: 2) { remove.tap() }
            let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: cell)
            XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed, pattern)
        }
    }

    @MainActor
    func testGuestCanCreateDisableAndPersistTopicFilterOffline() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let pattern = "gundem-" + String(UUID().uuidString.prefix(8)).lowercased()
        try openFilters(in: app)
        app.buttons["filtre kuralı ekle"].tap()
        let save = app.buttons["kaydet"]
        XCTAssertFalse(save.isEnabled)
        let field = app.textFields["engellenecek kelime veya desen..."]
        field.tap()
        field.typeText(pattern)
        save.tap()
        removeAfterTest(pattern, in: app)
        let toggle = app.switches[pattern].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.terminate()
        try openFilters(in: app)
        XCTAssertEqual(toggle.value as? String, "0")
    }

    @MainActor
    func testInvalidRegexCanBeCorrectedBeforeSaving() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try openFilters(in: app)
        app.buttons["filtre kuralı ekle"].tap()
        app.segmentedControls.buttons["regex"].tap()
        let field = app.textFields["engellenecek kelime veya desen..."]
        field.tap()
        let prefix = String(UUID().uuidString.prefix(8)).lowercased()
        field.typeText(prefix + "[a")
        app.buttons["kaydet"].tap()
        XCTAssertTrue(app.staticTexts["geçersiz regex deseni"].exists)
        field.tap()
        field.typeText("]")
        app.buttons["kaydet"].tap()
        removeAfterTest(prefix + "[a]", in: app)
        XCTAssertTrue(app.switches[prefix + "[a]"].firstMatch.waitForExistence(timeout: 5))
    }
}
