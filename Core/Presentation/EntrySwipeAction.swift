import Foundation

/// An action that can be bound to a horizontal swipe on an entry.
enum EntrySwipeAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case favorite
    case upvote
    case downvote
    case share
    case shareImage
    case copyText
    case openAuthor
    case blockAuthor
    case collapse

    var id: String { rawValue }

    var name: String {
        switch self {
        case .none: return "kapalı"
        case .favorite: return "favori"
        case .upvote: return "şükela"
        case .downvote: return "çok kötü"
        case .share: return "paylaş"
        case .shareImage: return "görsel paylaş"
        case .copyText: return "metni kopyala"
        case .openAuthor: return "yazar profili"
        case .blockAuthor: return "yazarı engelle"
        case .collapse: return "daralt"
        }
    }

    var systemImage: String {
        switch self {
        case .none: return "slash.circle"
        case .favorite: return "star.fill"
        case .upvote: return "chevron.up"
        case .downvote: return "chevron.down"
        case .share: return "square.and.arrow.up"
        case .shareImage: return "photo"
        case .copyText: return "doc.on.doc"
        case .openAuthor: return "person.fill"
        case .blockAuthor: return "hand.raised.fill"
        case .collapse: return "rectangle.compress.vertical"
        }
    }

    /// Mirrors the rules of the entry's own buttons: nothing that needs an
    /// account is offered while signed out, and nobody votes on or blocks
    /// themselves.
    func isAvailable(isLoggedIn: Bool, isOwnEntry: Bool) -> Bool {
        switch self {
        case .none:
            return false
        case .favorite:
            return isLoggedIn
        case .upvote, .downvote, .blockAuthor:
            return isLoggedIn && !isOwnEntry
        case .share, .shareImage, .copyText, .openAuthor, .collapse:
            return true
        }
    }
}

enum EntrySwipeEdge: String, CaseIterable, Identifiable, Sendable {
    /// Swiping the row towards the right reveals the leading edge.
    case leading
    case trailing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leading: return "sağa kaydırınca"
        case .trailing: return "sola kaydırınca"
        }
    }
}

/// Two actions per edge. The primary one also runs on a full swipe.
struct EntrySwipeConfiguration: Codable, Equatable, Sendable {
    var leadingPrimary: EntrySwipeAction
    var leadingSecondary: EntrySwipeAction
    var trailingPrimary: EntrySwipeAction
    var trailingSecondary: EntrySwipeAction

    static let standard = EntrySwipeConfiguration(
        leadingPrimary: .favorite,
        leadingSecondary: .upvote,
        trailingPrimary: .share,
        trailingSecondary: .shareImage
    )

    static let voting = EntrySwipeConfiguration(
        leadingPrimary: .upvote,
        leadingSecondary: .downvote,
        trailingPrimary: .favorite,
        trailingSecondary: .share
    )

    /// Folding an entry away sits on the full swipe in both directions.
    static let collapsing = EntrySwipeConfiguration(
        leadingPrimary: .collapse,
        leadingSecondary: .favorite,
        trailingPrimary: .collapse,
        trailingSecondary: .share
    )

    static let disabled = EntrySwipeConfiguration(
        leadingPrimary: .none,
        leadingSecondary: .none,
        trailingPrimary: .none,
        trailingSecondary: .none
    )

    func actions(for edge: EntrySwipeEdge, isLoggedIn: Bool, isOwnEntry: Bool) -> [EntrySwipeAction] {
        configuredActions(for: edge).filter {
            $0.isAvailable(isLoggedIn: isLoggedIn, isOwnEntry: isOwnEntry)
        }
    }

    /// A full swipe only ever runs the action the user put first. When that
    /// one is unavailable, the second must not silently take its place.
    func allowsFullSwipe(for edge: EntrySwipeEdge, isLoggedIn: Bool, isOwnEntry: Bool) -> Bool {
        let primary = edge == .leading ? leadingPrimary : trailingPrimary
        return primary != .blockAuthor
            && primary.isAvailable(isLoggedIn: isLoggedIn, isOwnEntry: isOwnEntry)
    }

    private func configuredActions(for edge: EntrySwipeEdge) -> [EntrySwipeAction] {
        let pair = edge == .leading
            ? [leadingPrimary, leadingSecondary]
            : [trailingPrimary, trailingSecondary]
        return pair[0] == pair[1] ? [pair[0]] : pair
    }
}
