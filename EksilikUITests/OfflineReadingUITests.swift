import XCTest

final class OfflineReadingUITests: XCTestCase {
    @MainActor
    func testDownloadTopicThenReadWithServerUnavailable() throws {
        continueAfterFailure = false
        let server = try TopicFixtureServer()
        defer { server.stop() }
        let app = XCUIApplication()
        app.launchEnvironment["EKSI_BASE_URL"] = try server.start()
        app.launchArguments = [
            "-onboardingState", "done",
            "-hasSeenEntryFilterSwipeOnboardingV2", "YES",
            "-hasSeenOfflineReadSwipeOnboarding", "YES",
            "-entryLayoutStyle", "classic",
        ]
        app.launch()
        let topic = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", server.title)).firstMatch
        XCTAssertTrue(topic.waitForExistence(timeout: 20), app.debugDescription)
        topic.tap()
        let options = app.buttons["başlık seçenekleri"]
        XCTAssertTrue(options.waitForExistence(timeout: 10))
        app.tapVisibleMenu(options)
        XCTAssertTrue(app.buttons["başlığı paylaş"].waitForExistence(timeout: 5))
        let download = app.buttons["başlığı çevrimdışı indir"]
        XCTAssertTrue(download.waitForExistence(timeout: 10))
        download.tap()
        let confirm = app.buttons[server.title + " başlığını çevrimdışı okumak için indir"]
        confirm.tap()
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: confirm)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 15), .completed)

        addTeardownBlock { @MainActor in
            self.openLibraryFromColdStart(app)
            let actions = app.buttons[server.title + " indirme seçenekleri"]
            if actions.waitForExistence(timeout: 3) {
                app.tapVisibleMenu(actions)
                let delete = app.buttons["sil"]
                XCTAssertTrue(delete.waitForExistence(timeout: 5))
                delete.tap()
                let absent = NSPredicate(format: "exists == false")
                let removed = XCTNSPredicateExpectation(predicate: absent, object: actions)
                XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
            }
        }
        app.terminate()
        server.stop()
        openLibraryFromColdStart(app)
        let savedTopic = app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@ AND NOT label ENDSWITH %@", server.title, "seçenekleri"
        )).firstMatch
        XCTAssertTrue(savedTopic.waitForExistence(timeout: 10), app.debugDescription)
        savedTopic.tap()
        let author = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "deneme yazarı"))
        XCTAssertTrue(author.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["okunan entry'leri gizle"].exists)
    }

    @MainActor
    private func openLibraryFromColdStart(_ app: XCUIApplication) {
        app.launch()
        let settings = app.tabBars.buttons["ayarlar"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let library = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "çevrimdışı okuma")).firstMatch
        for _ in 0..<4 where !library.isHittable { app.scrollViews.firstMatch.swipeUp() }
        library.tap()
    }
}
