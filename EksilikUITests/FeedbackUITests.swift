import XCTest

@MainActor
final class FeedbackUITests: XCTestCase {
    func testGuestCanEditFeedbackAndReturnToTheUnsentDraft() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingState", "done", "-isLoggedIn", "NO"]
        app.launchEnvironment["EKSI_BASE_URL"] = "http://127.0.0.1:1"
        app.launch()
        defer { app.terminate() }

        app.tapVisibleMainTab("ayarlar")
        XCTAssertTrue(app.staticTexts["misafir modundasın"].waitForExistence(timeout: 5))
        let row = app.buttons["settings.feedback"]
        let settings = app.scrollViews.firstMatch
        for _ in 0..<8 where !row.isHittable { settings.swipeUp() }
        XCTAssertTrue(row.isHittable)
        row.tap()

        let editor = app.textViews["feedback.message"]
        let send = app.navigationBars.buttons["feedback.send"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(send.exists)
        XCTAssertFalse(send.isEnabled)
        editor.tap()
        editor.typeText(" ")
        XCTAssertEqual(editor.value as? String, " ")
        XCTAssertFalse(send.isEnabled)

        let message = "Okuma ekraninda geri bildirim."
        editor.typeText(message)
        XCTAssertTrue(send.isEnabled)
        let back = app.navigationBars.buttons.matching(NSPredicate(format: "identifier != %@", "feedback.send"))
        back.firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String, " " + message)
        XCTAssertTrue(send.isEnabled)
    }
}
