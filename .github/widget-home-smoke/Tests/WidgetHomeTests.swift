import XCTest

@MainActor
final class WidgetHomeTests: XCTestCase {
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let app = XCUIApplication(bundleIdentifier: "emre.isik.Eksilik")

    func testQuickAccessWidgetOpensTheOfflineFixtureForDebe() throws {
        let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        guard name.hasPrefix("Eksilik-Widget-Smoke-") else {
            return XCTFail("This test requires a newly created Eksilik-Widget-Smoke simulator; received \(name)")
        }
        continueAfterFailure = false
        let title = "Cedar widget " + UUID().uuidString.prefix(6).lowercased()
        let server = try TopicFixtureServer { method, route in
            guard method == "GET", route.path == "/debe" else { return nil }
            return .html("<ul class='topic-list'><li><a href='/entry/73?debe=true'>"
                + "<span class='caption'>\(title)</span></a></li></ul>")
        }
        defer { server.stop() }
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = ["-onboardingState", "done", "-isLoggedIn", "NO", "-homeNavigationStyle", "classicBottom"]
        app.launch()
        let agenda = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", server.title)).firstMatch
        XCTAssertTrue(agenda.waitForExistence(timeout: 15), app.debugDescription)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(home.wait(for: .runningForeground, timeout: 8))
        capture("Home before widget installation")
        if !home.buttons.matching(identifier: "debe").allElementsBoundByIndex.contains(where: { $0.isHittable }) {
            try openGallery()
            try selectQuickAccessWidget()
            try addWidget()
        }
        try tapDebe()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), home.debugDescription)
        let result = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", title))
        XCTAssertTrue(result.firstMatch.waitForExistence(timeout: 12), app.debugDescription)
        let appShot = XCTAttachment(screenshot: app.screenshot())
        appShot.name = "Local debe destination after SpringBoard tapped the widget"
        appShot.lifetime = .keepAlways
        add(appShot)
    }

    private func openGallery() throws {
        if home.searchFields["Search Widgets"].isHittable { return }
        let edit = element(["Edit", "Düzenle"])
        if !edit.isHittable {
            let icons = home.icons.allElementsBoundByIndex
            let firstIcon = try XCTUnwrap(icons.first { $0.isHittable && $0.frame.width < 115 }, home.debugDescription)
            firstIcon.press(forDuration: 1.2)
            let editHome = element(["Edit Home Screen", "Ana Ekranı Düzenle"])
            if editHome.waitForExistence(timeout: 4) { editHome.tap() }
        }
        XCTAssertTrue(edit.waitForExistence(timeout: 5), home.debugDescription)
        edit.tap()
        let addWidget = element(["Add Widget", "Add Widgets", "Araç Takımı Ekle"])
        XCTAssertTrue(addWidget.waitForExistence(timeout: 5), home.debugDescription)
        addWidget.tap()
    }

    private func selectQuickAccessWidget() throws {
        let search = home.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 6), home.debugDescription)
        search.tap()
        if let query = search.value as? String, query != search.placeholderValue, !query.isEmpty {
            search.buttons["Clear text"].tap()
        }
        search.typeText("ek$ilik")
        let matches = home.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "ek$ilik"))
        var selection: XCUIElement?
        let available = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            selection = matches.allElementsBoundByIndex.first {
                $0.elementType != .icon && $0.elementType != .searchField && $0.isHittable
            }
            return selection != nil
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [available], timeout: 45), .completed, home.debugDescription)
        let target = try XCTUnwrap(selection)
        target.tap()
        let install = installButton
        XCTAssertTrue(install.waitForExistence(timeout: 6), home.debugDescription)
        let quick = home.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@ AND value CONTAINS[c] %@",
                                                     "kısayollar", "Medium")).firstMatch
        // Quick access is the last widget in the bundle, after every size of the others.
        for _ in 0..<24 where !quick.exists {
            let left = home.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.52))
            let right = home.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.52))
            right.press(forDuration: 0.05, thenDragTo: left)
        }
        XCTAssertTrue(quick.waitForExistence(timeout: 5), home.debugDescription)
        capture("Quick access gallery choice")
    }

    private func addWidget() throws {
        let install = installButton
        XCTAssertTrue(install.isHittable, home.debugDescription)
        install.tap()
        let done = element(["Done", "Bitti"])
        if done.waitForExistence(timeout: 8) { done.tap() }
        capture("Quick access on the Home Screen")
    }

    private func tapDebe() throws {
        let direct = element(["debe"])
        if direct.waitForExistence(timeout: 5), direct.isHittable { direct.tap(); return }
        let widget = try XCTUnwrap(home.descendants(matching: .any).allElementsBoundByIndex.first {
            $0.isHittable && $0.label.localizedCaseInsensitiveContains("ek$ilik") && $0.frame.width > 150
                && $0.frame.width < home.frame.width
        }, home.debugDescription)
        widget.coordinate(withNormalizedOffset: CGVector(dx: 0.26, dy: 0.78)).tap()
    }

    private var installButton: XCUIElement {
        home.buttons.matching(NSPredicate(format: "label ENDSWITH %@ OR label ENDSWITH %@",
                                         "Add Widget", "Araç Takımı Ekle")).firstMatch
    }

    private func element(_ labels: [String]) -> XCUIElement {
        home.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", labels)).firstMatch
    }

    private func capture(_ title: String) {
        let image = XCTAttachment(screenshot: home.screenshot())
        image.name = title
        image.lifetime = .keepAlways
        add(image)
        let hierarchy = XCTAttachment(string: home.debugDescription)
        hierarchy.name = title + " accessibility tree"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }
}
