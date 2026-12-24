import XCTest

@MainActor
final class OnboardingUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(_ state: String) {
        continueAfterFailure = false
        app.launchArguments = [
            "-onboardingState", state,
            "-isLoggedIn", "NO",
            "-baseURL", "http://127.0.0.1:1",
        ]
        app.launch()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ identifier: String) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 10), identifier)
        for _ in 0..<6 where !button.isHittable { app.swipeUp() }
        button.tap()
    }

    func testAnswersShapeTheAppAndAreAskedOnlyOnce() {
        launch("pending")
        let next = app.buttons["onboarding.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(next.isEnabled)
        capture("onboarding-1-empty")

        for client in ["eksiApp", "eksiDeck", "sukela"] {
            tap("onboarding.client.\(client)")
            XCTAssertTrue(app.buttons["onboarding.client.\(client)"].isSelected)
            capture("onboarding-1-\(client)")
        }
        next.tap()

        let theme = app.buttons["onboarding.theme.1"]
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        XCTAssertTrue(theme.isSelected, "Şükela Reader starts with the light theme")
        capture("onboarding-2-sukela")
        tap("onboarding.theme.0")
        XCTAssertTrue(app.buttons["onboarding.theme.0"].isSelected)
        let size = app.staticTexts["onboarding.fontSize"]
        for _ in 0..<4 where !app.buttons["yazıyı büyüt"].isHittable { app.swipeUp() }
        let before = size.label
        app.buttons["yazıyı büyüt"].tap()
        XCTAssertNotEqual(size.label, before)
        app.buttons["yazıyı küçült"].tap()
        XCTAssertEqual(size.label, before)
        capture("onboarding-2-dark")
        next.tap()

        XCTAssertTrue(app.buttons["onboarding.navigation.classicBottom"].waitForExistence(timeout: 5))
        capture("onboarding-3-top")
        let swipe = app.buttons["onboarding.swipe.collapsing"]
        for _ in 0..<4 where !swipe.isHittable { app.swipeUp() }
        XCTAssertTrue(swipe.isSelected)
        capture("onboarding-3-bottom")

        app.buttons["onboarding.back"].tap()
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertEqual(next.label, "başla")
        next.tap()

        XCTAssertTrue(app.tabBars.buttons.matching(identifier: "ayarlar").firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(next.exists)
        capture("onboarding-4-app")

        // Without the launch argument the stored answer decides.
        app.terminate()
        app.launchArguments = ["-isLoggedIn", "NO", "-baseURL", "http://127.0.0.1:1"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons.matching(identifier: "ayarlar").firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(next.exists)

        app.tapVisibleMainTab("ayarlar")
        tap("settings.experience")
        XCTAssertTrue(app.buttons["experience.sukela"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !app.buttons["experience.undo"].isHittable { app.swipeUp() }
        app.buttons["experience.undo"].tap()
    }

    func testQuestionsCanBeSkippedAndAskedAgainFromSettings() {
        launch("pending")
        tap("onboarding.skip")
        XCTAssertTrue(app.tabBars.buttons.matching(identifier: "ayarlar").firstMatch.waitForExistence(timeout: 10))
        app.tapVisibleMainTab("ayarlar")
        tap("settings.experience")
        XCTAssertTrue(app.buttons["experience.sukela"].waitForExistence(timeout: 5))
        let couldUndo = app.buttons["experience.undo"].exists
        tap("experience.onboarding")

        tap("onboarding.client.eksiDeck")
        XCTAssertTrue(app.buttons["onboarding.client.eksiDeck"].isSelected)
        tap("onboarding.next")
        XCTAssertTrue(app.buttons["onboarding.theme.0"].waitForExistence(timeout: 5))
        capture("onboarding-again-eksideck")
        tap("onboarding.back")
        tap("onboarding.client.none")
        XCTAssertEqual(app.buttons["onboarding.skip"].label, "kapat")
        tap("onboarding.skip")

        XCTAssertTrue(app.buttons["experience.onboarding"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["experience.undo"].exists, couldUndo)
    }
}
