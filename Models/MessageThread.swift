import Foundation

struct MessageThread: Identifiable {
    let id: String
    let username: String
    let preview: String
    let date: String
    let messageCount: String
    let link: String
    var isUnread: Bool
    /// Nil when the user has no picture of their own.
    var avatarURL: String?
}
