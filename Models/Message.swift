import Foundation

enum MessageDirection: Equatable, Sendable {
    case incoming
    case outgoing
    case unknown
}

struct Message: Identifiable {
    let id: String
    let contentHTML: String
    let contentText: String
    let sender: String
    let date: String
    let direction: MessageDirection
}

/// The messages of a conversation loaded so far, oldest first.
struct MessageConversation {
    var messages: [Message]
    /// Set while the server holds messages older than the first one here.
    var olderThreadID: String?
    var participantAvatarURL: String?
}
