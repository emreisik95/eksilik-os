import XCTest

@MainActor
final class HomeTabVisibilityUITests: XCTestCase {
    private let app = XCUIApplication()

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

    func testHomeTabVisibilityPersistsAndRestoresItsOriginalState() {
        continueAfterFailure = false
        app.launchReleaseGuest()
        app.tapVisibleMainTab("anasayfa")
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
}
