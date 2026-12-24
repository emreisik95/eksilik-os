import XCTest

@MainActor
final class SettingsAndGuestUITests: XCTestCase {
    private let app = XCUIApplication()
    private var systemShowsIconAlert = false

    private func launchGuest() throws {
        continueAfterFailure = false
        let server = try TopicFixtureServer()
        addTeardownBlock { server.stop() }
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = ["-onboardingState", "done", "-homeNavigationStyle", "classicBottom"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons.matching(identifier: "ayarlar").firstMatch.waitForExistence(timeout: 20))
    }

    private func row(_ name: String) -> XCUIElement {
        let label = NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")
        return app.buttons.matching(label).firstMatch
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<7 where !element.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable, element.description)
    }

    private func openSettings(_ name: String) {
        app.tapVisibleMainTab("ayarlar")
        let target = row(name)
        reveal(target)
        target.tap()
    }

    private func relaunch() {
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons.matching(identifier: "anasayfa").firstMatch.waitForExistence(timeout: 20))
    }

    func testThemeChoiceSurvivesLaunchAndCanBeRestored() throws {
        try launchGuest()
        app.tapVisibleMainTab("ayarlar")
        let settingsRow = row("tema")
        reveal(settingsRow)
        let names = [
            "dark", "light", "oldschool", "x", "oled", "notebook", "bosphorus", "burgundy",
            "terminal", "lilac", "solar dark", "solar light", "ice", "coffee", "high contrast",
        ]
        let original = try XCTUnwrap(names.first { settingsRow.label.hasSuffix(", " + $0) })
        let replacement = original == "light" ? "dark" : "light"
        settingsRow.tap()
        let newTheme = row(replacement)
        reveal(newTheme)
        newTheme.tap()
        addTeardownBlock { @MainActor in
            self.relaunch()
            self.openSettings("tema")
            let previous = self.row(original)
            self.reveal(previous)
            previous.tap()
            XCTAssertEqual(previous.value as? String, "seçili")
        }
        XCTAssertEqual(newTheme.value as? String, "seçili")
        relaunch()
        app.tapVisibleMainTab("ayarlar")
        reveal(settingsRow)
        XCTAssertTrue(settingsRow.label.hasSuffix(", " + replacement), settingsRow.label)
        settingsRow.tap()
        XCTAssertEqual(row(replacement).value as? String, "seçili")
    }

    func testNewAppIconCanBeAppliedAndOldschoolRestored() throws {
        try launchGuest()
        openSettings("uygulama ikonu")
        let oldschool = app.buttons["oldschool uygulama ikonu"]
        XCTAssertTrue(oldschool.waitForExistence(timeout: 5))
        if oldschool.value as? String != "seçili" {
            applyIcon(oldschool)
        }
        capture("icons-top")
        let cat = app.buttons["kedi uygulama ikonu"]
        reveal(cat)
        applyIcon(cat)
        capture("icons-new")
        for _ in 0..<7 where !oldschool.isHittable {
            app.swipeDown()
        }
        applyIcon(oldschool)
    }

    /// iOS confirms every icon change with its own alert, which blocks the app until it is dismissed.
    /// Tapping through SpringBoard keeps XCTest from waiting a minute for the blocked app to become idle.
    ///
    /// The iOS 26.2 simulator on CI can't load that alert. It saves the first change but reports an
    /// input/output error, and it refuses the next change as temporarily unavailable. The app must show
    /// the first as a success, and the second as an error without selecting the icon. Where iOS has shown
    /// its alert, every change has to succeed.
    private func applyIcon(_ element: XCUIElement) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let refusal = app.alerts["ikon değiştirilemedi"]
        for _ in 0..<3 {
            let frame = element.frame
            springboard.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY))
                .tap()
            let confirmation = springboard.alerts.buttons.firstMatch
            if confirmation.waitForExistence(timeout: 10) {
                systemShowsIconAlert = true
                confirmation.tap()
            }
            let selected = expectation(for: NSPredicate(format: "value == %@", "seçili"), evaluatedWith: element)
            if XCTWaiter().wait(for: [selected], timeout: 5) == .completed {
                return
            }
            XCTAssertTrue(refusal.waitForExistence(timeout: 5), "the icon is not selected and no error appeared")
            let reason = refusal.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
            let known = ["Input/output error", "Resource temporarily unavailable"]
            XCTAssertTrue(known.contains(where: reason.contains), reason)
            refusal.buttons["tamam"].tap()
            XCTAssertTrue(refusal.waitForNonExistence(timeout: 5))
        }
        XCTAssertFalse(systemShowsIconAlert, "the app icon could not be changed in three tries")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testHomeTabVisibilityPersistsAndRestoresItsOriginalState() throws {
        try launchGuest()
        let homeTab = "bugün"
        let initiallyVisible = app.buttons[homeTab].exists
        openSettings("sekmeleri düzenle")
        let toggle = row(homeTab)
        reveal(toggle)
        let original = initiallyVisible ? "görünür" : "gizli"
        XCTAssertEqual(toggle.value as? String, original)
        addTeardownBlock { @MainActor in
            self.relaunch()
            self.openSettings("sekmeleri düzenle")
            self.reveal(toggle)
            if toggle.value as? String != original {
                toggle.tap()
            }
            XCTAssertEqual(toggle.value as? String, original)
            self.app.tapVisibleMainTab("anasayfa")
            XCTAssertEqual(self.app.buttons[homeTab].exists, initiallyVisible)
        }
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, initiallyVisible ? "gizli" : "görünür")
        app.tapVisibleMainTab("anasayfa")
        XCTAssertEqual(app.buttons[homeTab].exists, !initiallyVisible)
        relaunch()
        XCTAssertEqual(app.buttons[homeTab].exists, !initiallyVisible)
    }

    func testGuestProfileOpensTheLoginWebViewAndKeepsAccountActionsHidden() throws {
        try launchGuest()
        let bar = app.tabBars.firstMatch
        app.tapVisibleMainTab("giriş yap")
        let logins = app.buttons.matching(NSPredicate(format: "label == %@", "giriş yap"))
        let login = try XCTUnwrap(logins.allElementsBoundByIndex.first {
            $0.isHittable && !$0.frame.intersects(bar.frame)
        })
        login.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["giriş yap"].exists)
        app.tapVisibleMainTab("ayarlar")
        XCTAssertTrue(app.staticTexts["misafir modundasın"].waitForExistence(timeout: 5))
        XCTAssertFalse(row("çıkış yap").exists)
        XCTAssertFalse(row("hesap tercihleri").exists)
        let settingsLogin = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "giriş yap,")).firstMatch
        reveal(settingsLogin)
        settingsLogin.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 10))
    }
}
