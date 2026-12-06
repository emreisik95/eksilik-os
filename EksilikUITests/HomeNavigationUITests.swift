import XCTest

@MainActor
final class HomeNavigationUITests: XCTestCase {
    private let app = XCUIApplication()
    private let styles = ["klasik alt bar", "üst şerit", "yüzen dock", "yan panel", "menü başlatıcı"]

    func testFiveNavigationStylesControlTheHomeFeedAndRestoreOriginalPreference() throws {
        continueAfterFailure = false
        let server = try TopicFixtureServer()
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = ["-isLoggedIn", "NO"]
        addTeardownBlock { server.stop() }
        app.launch()
        let settings = app.tabBars.buttons.matching(identifier: "ayarlar").firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        app.tapVisibleMainTab("ayarlar")
        let row = settingsNavigationRow()
        reveal(row)
        let original = try XCTUnwrap(styles.first { row.label.hasSuffix($0) }, row.label)
        addTeardownBlock { @MainActor in
            self.app.terminate()
            self.app.launch()
            self.app.tapVisibleMainTab("ayarlar")
            let row = self.settingsNavigationRow()
            self.reveal(row)
            row.tap()
            self.pick(original)
            self.app.terminate()
        }
        row.tap()

        for style in styles {
            if !app.navigationBars["ana sayfa navigasyonu"].exists {
                app.tapVisibleMainTab("ayarlar")
                if !app.navigationBars["ana sayfa navigasyonu"].exists {
                    reveal(row)
                    row.tap()
                }
            }
            pick(style)
            app.tapVisibleMainTab("anasayfa")
            try exercise(style, story: server.title)
        }
    }

    private func settingsNavigationRow() -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "navigasyon görünümü")).firstMatch
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<4 where !element.isHittable { app.swipeUp() }
        for _ in 0..<4 where !element.isHittable { app.swipeDown() }
        XCTAssertTrue(element.isHittable, element.description)
    }

    private func pick(_ style: String) {
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", style + ",")).firstMatch
        reveal(option)
        option.tap()
        XCTAssertEqual(option.value as? String, "seçili", style)
        let preview = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", style + " ana sayfa önizlemesi")
        ).firstMatch
        for _ in 0..<3 where !preview.exists { app.swipeDown() }
        XCTAssertTrue(preview.waitForExistence(timeout: 5), style)
    }

    private func exercise(_ style: String, story: String) throws {
        let agenda = app.buttons["gündem"].firstMatch
        let today = app.buttons["bugün"].firstMatch
        switch style {
        case "klasik alt bar":
            XCTAssertTrue(today.waitForExistence(timeout: 5))
            XCTAssertGreaterThan(today.frame.midY, app.frame.midY)
            today.tap()
            XCTAssertEqual(today.value as? String, "seçili")
            agenda.tap()
            XCTAssertEqual(agenda.value as? String, "seçili")
        case "üst şerit":
            XCTAssertTrue(today.waitForExistence(timeout: 5))
            XCTAssertLessThan(today.frame.midY, app.frame.midY)
            today.tap()
            agenda.tap()
        case "yüzen dock":
            // The active dock capsule displays a title. Its neighbours are compact icon buttons.
            let selected = try XCTUnwrap(app.buttons.allElementsBoundByIndex.first {
                $0.isHittable && $0.label.contains("gündem") && $0.frame.midY > app.frame.midY
            })
            let buttons = app.buttons.allElementsBoundByIndex.filter {
                $0.isHittable && abs($0.frame.midY - selected.frame.midY) < 3
            }
            XCTAssertTrue(buttons.contains { $0.frame.width + 8 < selected.frame.width })
            selected.tap()
        case "yan panel":
            let open = app.buttons["yan paneli aç"]
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            open.tap()
            XCTAssertTrue(app.staticTexts["sekmeni seç"].waitForExistence(timeout: 5))
            let item = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "gündem")).firstMatch
            item.tap()
            XCTAssertTrue(open.waitForExistence(timeout: 5))
        case "menü başlatıcı":
            let menu = app.buttons["tüm sekmeler"]
            XCTAssertTrue(menu.waitForExistence(timeout: 5))
            app.tapVisibleMenu(menu)
            today.tap()
            app.tapVisibleMenu(menu)
            agenda.tap()
        default:
            XCTFail("Unknown navigation style " + style)
        }
        let loaded = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", story)).firstMatch
        XCTAssertTrue(loaded.waitForExistence(timeout: 10), style)
    }
}

extension XCUIApplication {
    func tapVisibleMenu(_ menu: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        // Some iOS versions expose a labelled SwiftUI Menu as a wrapper around its native button.
        let bounds = menu.frame
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        guard !bounds.isEmpty, frame.contains(center) else {
            return XCTFail("Menu is outside the app window: \(menu)", file: file, line: line)
        }
        coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: center.x - frame.minX, dy: center.y - frame.minY))
            .tap()
    }
}
