import Foundation
import WidgetKit

enum SessionPrivacyCleanup {
    static func perform() {
        perform(
            clearCookies: {
                CookiePersistence.shared.clear()
                Task { @MainActor in
                    await CookiePersistence.shared.clearWebViewCookies()
                }
            },
            clearDrafts: { EntryDraftStore.shared.clearAll() },
            clearFollowingSnapshot: {
                WidgetSnapshotStore.shared.clear(source: .following)
            },
            clearReadingHistory: { ReadingHistoryStore.shared.clear() },
            reloadWidgets: {
                WidgetCenter.shared.reloadTimelines(ofKind: "EksilikWidget")
            }
        )
    }

    static func perform(
        clearCookies: () -> Void,
        clearDrafts: () -> Void,
        clearFollowingSnapshot: () -> Void,
        clearReadingHistory: () -> Void,
        reloadWidgets: () -> Void
    ) {
        clearCookies()
        clearDrafts()
        clearFollowingSnapshot()
        clearReadingHistory()
        reloadWidgets()
    }
}
