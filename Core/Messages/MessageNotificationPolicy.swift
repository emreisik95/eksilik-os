import Foundation

enum MessageNotificationPolicy {
    static func badgeValue(
        for tab: MainTab,
        hasUnreadMessages: Bool,
        hasUnreadEvents: Bool = false
    ) -> Int? {
        switch tab {
        case .profile: return hasUnreadMessages ? 1 : nil
        case .events: return hasUnreadEvents ? 1 : nil
        case .home, .search, .settings: return nil
        }
    }
}
