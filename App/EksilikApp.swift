import SwiftUI
import UIKit

@main
struct EksilikApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // First, because a first launch is recognised by empty preferences.
        _ = OnboardingState.shared
        let backButton = UIBarButtonItem.appearance(
            whenContainedInInstancesOf: [UINavigationBar.self]
        )
        let iconOnlyOffset = UIOffset(horizontal: -1_000, vertical: 0)
        backButton.setBackButtonTitlePositionAdjustment(iconOnlyOffset, for: .default)
        backButton.setBackButtonTitlePositionAdjustment(iconOnlyOffset, for: .compact)
        OpenFeedIntent.open = { QuickActionCenter.shared.receive(url: $0) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .backgroundTask(.appRefresh(UnreadMonitor.refreshTaskID)) {
            await UnreadMonitor.shared.runInBackground()
        }
    }
}
