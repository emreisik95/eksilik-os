import XCTest

extension XCUIApplication {
    @MainActor
    func launchReleaseGuest() {
        launchArguments = [
            "-onboardingState", "done",
            "-isLoggedIn", "NO",
            "-baseURL", "http://127.0.0.1:1",
            "-homeNavigationStyle", "classicBottom",
        ]
        launch()
    }
}
