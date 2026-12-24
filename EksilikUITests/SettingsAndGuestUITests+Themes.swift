import XCTest

extension SettingsAndGuestUITests {
    private static let themeNames = [
        "dark", "light", "oldschool", "x", "oled", "notebook", "bosphorus", "burgundy",
        "terminal", "lilac", "solar dark", "solar light", "ice", "coffee", "high contrast",
    ]

    func testOwnThemeCanBeMadeSharedAndDeleted() throws {
        try launchGuest()
        app.tapVisibleMainTab("ayarlar")
        let settingsRow = row("tema")
        reveal(settingsRow)
        let original = try XCTUnwrap(Self.themeNames.first { settingsRow.label.hasSuffix(", " + $0) })
        settingsRow.tap()
        addTeardownBlock { @MainActor in self.removeOwnThemes(selecting: original) }

        row("kendi temanı oluştur").tap()
        XCTAssertTrue(app.navigationBars["yeni tema"].waitForExistence(timeout: 5))
        replaceText(of: app.textFields["tema adı"], with: "deneme")
        chooseBase("ice")
        replaceText(of: app.textFields["link hex kodu"], with: "#FFAA00")
        XCTAssertTrue(app.buttons["link, #FFAA00"].exists)
        let reset = row("ice renklerine sıfırla")
        scroll(to: reset, down: false)
        reset.tap()
        tapDialogButton("ice renklerine dön")
        XCTAssertTrue(app.buttons["link, #FFAA00"].waitForNonExistence(timeout: 5))

        // Touching the preview marks the colors it uses and brings them into view.
        app.buttons["sekme çubuğu"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'sekme, #'"))
            .firstMatch.waitForExistence(timeout: 5))
        let copy = app.buttons["kodu kopyala"]
        scroll(to: copy, down: true)
        copy.tap()
        XCTAssertTrue(app.buttons["kopyalandı"].waitForExistence(timeout: 3))
        capture("theme-editor")
        app.buttons["kaydet"].tap()

        let saved = row("deneme")
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertEqual(saved.value as? String, "seçili")

        chooseAction("yeniden adlandır", of: "deneme")
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(" iki")
        app.alerts.buttons["kaydet"].tap()
        XCTAssertTrue(row("deneme iki").waitForExistence(timeout: 5))
        chooseAction("çoğalt", of: "deneme iki")
        XCTAssertTrue(row("deneme iki kopyası").waitForExistence(timeout: 5))
        capture("theme-list")
    }

    func testAThemeCodeIsCheckedBeforeItOpens() throws {
        try launchGuest()
        openSettings("tema")
        row("kod ile içe aktar").tap()
        let editor = app.textViews["tema kodu"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("merhaba")
        XCTAssertTrue(app.staticTexts["kod \"eksilik-tema:\" ile başlamalı"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["devam"].isEnabled)
        app.buttons["temizle"].tap()
        XCTAssertTrue(app.buttons["temizle"].waitForNonExistence(timeout: 5))
        app.buttons["vazgeç"].tap()

        // A new theme is never lost without asking.
        let create = row("kendi temanı oluştur")
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        XCTAssertTrue(app.navigationBars["yeni tema"].waitForExistence(timeout: 5))
        app.buttons["vazgeç"].tap()
        tapDialogButton("temayı at")
        XCTAssertTrue(app.navigationBars["yeni tema"].waitForNonExistence(timeout: 5))
    }

    func testReadingFontCanBeChangedAndRestored() throws {
        try launchGuest()
        openSettings("okuma yazı tipi")
        let selected = app.buttons.matching(NSPredicate(format: "value == 'seçili'")).firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 5))
        let original = try XCTUnwrap(selected.label.components(separatedBy: ",").first)
        let replacement = row(original == "new york" ? "sistem" : "new york")
        reveal(replacement)
        replacement.tap()
        addTeardownBlock { @MainActor in
            let previous = self.row(original)
            self.scroll(to: previous, down: false)
            previous.tap()
            XCTAssertEqual(previous.value as? String, "seçili")
        }
        XCTAssertEqual(replacement.value as? String, "seçili")
    }

    // MARK: - Steps

    private func replaceText(of field: XCUIElement, with text: String) {
        scroll(to: field, down: true)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        field.typeText(text + "\n")
        XCTAssertEqual(field.value as? String, text)
    }

    private func chooseBase(_ name: String) {
        let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'başlangıç teması, '")).firstMatch
        scroll(to: menu, down: false)
        menu.tap()
        let choice = app.buttons[name]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        let confirm = app.buttons["\(name) renklerini kullan"]
        if confirm.waitForExistence(timeout: 2) { confirm.tap() }
        XCTAssertTrue(app.buttons["başlangıç teması, \(name)"].waitForExistence(timeout: 5))
    }

    private func chooseAction(_ action: String, of theme: String) {
        app.buttons["\(theme) seçenekleri"].tap()
        let item = app.buttons[action]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
    }

    private func tapDialogButton(_ name: String) {
        let button = app.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 5), name)
        button.tap()
    }

    /// Drags the lower half of the screen, because the theme editor keeps its preview above the list.
    private func scroll(to element: XCUIElement, down: Bool) {
        for _ in 0..<12 where !(element.exists && element.isHittable) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: down ? 0.85 : 0.6))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: down ? 0.6 : 0.85))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(element.isHittable, element.description)
    }

    private func removeOwnThemes(selecting original: String) {
        relaunch()
        openSettings("tema")
        for name in ["deneme iki kopyası", "deneme iki", "deneme"] where row(name).exists {
            chooseAction("sil", of: name)
            tapDialogButton("\(name) temasını sil")
            XCTAssertTrue(row(name).waitForNonExistence(timeout: 5))
        }
        let previous = row(original)
        reveal(previous)
        previous.tap()
        XCTAssertEqual(previous.value as? String, "seçili")
    }
}
