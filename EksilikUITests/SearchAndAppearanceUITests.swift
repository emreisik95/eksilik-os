import XCTest

final class SearchAndAppearanceUITests: XCTestCase {
    @MainActor
    private func launchGuest() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingState", "done"]
        app.launchEnvironment["EKSI_BASE_URL"] = "http://127.0.0.1:1"
        app.launch()
        XCTAssertTrue(app.tabBars.buttons.matching(identifier: "ayarlar").firstMatch.waitForExistence(timeout: 20))
        return app
    }

    @MainActor
    func testGuestSearchDistinguishesShortInputAndClearing() {
        let app = launchGuest()
        XCTAssertFalse(app.tabBars.buttons["olay"].exists)
        app.tapVisibleMainTab("ara")
        let query = app.textFields["başlık, @yazar veya #entry ara..."]
        query.tap()
        query.typeText("b")
        XCTAssertTrue(app.staticTexts["bir harf daha yaz"].waitForExistence(timeout: 5))
        app.buttons["aramayı temizle"].tap()
        XCTAssertFalse(app.staticTexts["bir harf daha yaz"].exists)
        XCTAssertFalse(app.buttons["aramayı temizle"].exists)
        XCTAssertEqual(query.value as? String, query.placeholderValue)
    }

    @MainActor
    func testEntryLayoutSelectionUpdatesPreviewAndSurvivesRelaunch() throws {
        let app = launchGuest()
        app.tapVisibleMainTab("ayarlar")
        let layout = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "entry görünümü")).firstMatch
        let styles = [
            "klasik ekşi", "ekşi uygulaması", "Şükela Reader", "EkşiDeck", "X", "Instagram",
            "LinkedIn", "Reddit", "okuma", "terminal", "minimal",
        ]
        let original = try XCTUnwrap(styles.first { layout.label.hasSuffix($0) }, layout.label)
        addTeardownBlock { @MainActor in
            app.terminate()
            app.launch()
            app.tapVisibleMainTab("ayarlar")
            layout.tap()
            let previous = app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH %@", original + ",")
            ).firstMatch
            for _ in 0..<5 where !previous.isHittable { app.scrollViews.firstMatch.swipeUp() }
            XCTAssertTrue(previous.isHittable, original)
            previous.tap()
            XCTAssertEqual(previous.value as? String, "seçili")
        }
        layout.tap()
        for style in styles {
            let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", style + ",")).firstMatch
            for _ in 0..<4 where !option.isHittable { app.scrollViews.firstMatch.swipeUp() }
            XCTAssertTrue(option.isHittable, style)
            option.tap()
            XCTAssertEqual(option.value as? String, "seçili", style)
        }
        app.terminate()
        app.launch()
        app.tapVisibleMainTab("ayarlar")
        XCTAssertTrue(layout.label.contains("minimal"), layout.label)
    }
}

extension XCUIApplication {
    @MainActor
    func tapVisibleMainTab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let regularWidth = windows.firstMatch.frame.width >= 700
        let controls = regularWidth ? descendants(matching: .any) : tabBars.buttons
        let matches = controls.matching(identifier: name)
        // The tab exists while the splash screen still covers it, so existing isn't enough.
        let deadline = Date(timeIntervalSinceNow: 15)
        var target: XCUIElement?
        repeat {
            guard matches.firstMatch.waitForExistence(timeout: 10) else { break }
            target = matches.allElementsBoundByIndex.filter(\.isHittable).min { $0.frame.minY < $1.frame.minY }
        } while target == nil && Date() < deadline
        guard let target else {
            return XCTFail("No hittable main tab named \(name) in \(debugDescription)", file: file, line: line)
        }
        target.tap()
    }
}
