import XCTest

extension XCUIApplication {
    @MainActor
    func launchReleaseGuest() {
        launchArguments = [
            "-isLoggedIn", "NO",
            "-baseURL", "http://127.0.0.1:1",
            "-homeNavigationStyle", "classicBottom",
        ]
        launch()
    }

    @MainActor
    func tapVisibleMainTab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let matches = tabBars.buttons.matching(identifier: name)
        guard matches.firstMatch.waitForExistence(timeout: 10),
              let target = matches.allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            return XCTFail("No hittable main tab named " + name, file: file, line: line)
        }
        target.tap()
    }
}
