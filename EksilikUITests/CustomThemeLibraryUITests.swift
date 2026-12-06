import XCTest

@MainActor
final class CustomThemeLibraryUITests: XCTestCase {
    private let app = XCUIApplication()

    func testCreateDuplicateAndDeleteASelectedCustomThemeAcrossColdLaunch() throws {
        continueAfterFailure = false
        let server = try TopicFixtureServer()
        addTeardownBlock { server.stop() }
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launch()
        let settingsRow = openSettings()
        let original = String(settingsRow.label.dropFirst("tema, ".count))
        XCTAssertFalse(original.isEmpty, settingsRow.label)
        settingsRow.tap()

        let name = "QA " + UUID().uuidString.prefix(8)
        let copy = name + " kopyası"
        addTeardownBlock { @MainActor in
            self.restore(original, removing: [copy, name])
        }

        let dark = choice("dark")
        XCTAssertTrue(dark.waitForExistence(timeout: 5))
        dark.tap()
        XCTAssertEqual(dark.value as? String, "seçili")
        createTheme(named: name)
        let created = choice(name)
        XCTAssertTrue(created.waitForExistence(timeout: 8))
        XCTAssertEqual(created.value as? String, "seçili")
        XCTAssertTrue(created.label.contains("temel: dark"), created.label)
        app.tapVisibleMenu(options(name))
        app.buttons["çoğalt"].tap()
        let duplicate = choice(copy)
        XCTAssertTrue(duplicate.waitForExistence(timeout: 8))
        XCTAssertTrue(duplicate.label.contains("temel: dark"), duplicate.label)
        XCTAssertEqual(created.value as? String, "seçili")
        duplicate.tap()

        app.terminate()
        app.launch()
        let restored = openSettings()
        XCTAssertTrue(restored.label.hasSuffix(copy), restored.label)
        restored.tap()
        XCTAssertEqual(duplicate.value as? String, "seçili")
        delete(copy)
        XCTAssertEqual(dark.value as? String, "seçili")
        XCTAssertTrue(created.exists)
        delete(name)
        XCTAssertEqual(dark.value as? String, "seçili")
    }

    private func restore(_ original: String, removing fixtures: [String]) {
        app.terminate()
        app.launch()
        openSettings().tap()
        for fixture in fixtures where options(fixture).exists {
            delete(fixture)
        }
        let previous = choice(original)
        for _ in 0..<8 where !previous.isHittable { app.swipeUp() }
        XCTAssertTrue(previous.isHittable, original)
        previous.tap()
        XCTAssertEqual(previous.value as? String, "seçili")
        app.terminate()
    }

    private func createTheme(named name: String) {
        let create = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "kendi temanı oluştur")).firstMatch
        create.tap()
        let field = app.textFields["tema adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 8), app.debugDescription)
        field.tap()
        field.typeKey("a", modifierFlags: .command)
        field.typeText(name)
        XCTAssertEqual(field.value as? String, name)
        app.buttons["kaydet"].tap()
    }

    private func openSettings() -> XCUIElement {
        app.tapVisibleMainTab("ayarlar")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "tema, ")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8), app.debugDescription)
        return row
    }

    private func choice(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ", ")).firstMatch
    }

    private func options(_ name: String) -> XCUIElement { app.buttons[name + " seçenekleri"] }

    private func delete(_ name: String) {
        app.tapVisibleMenu(options(name))
        app.buttons["sil"].tap()
        let confirm = app.buttons[name + " temasını sil"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: choice(name))
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
    }
}
