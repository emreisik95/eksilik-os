import SwiftUI
import UIKit

/// Adds the user's configured swipe actions to an entry row.
struct EntrySwipeModifier: ViewModifier {
    let entry: Entry
    let isCollapsed: Bool
    let onNavigate: @MainActor (Route) -> Void
    let onFavorite: () -> Void
    let onVote: (Int) -> Void
    let onToggleCollapse: () -> Void

    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var session: SessionManager
    @ObservedObject private var experience = ReadingExperienceStore.shared
    @State private var asksToBlock = false
    @State private var blockResult: String?

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading, allowsFullSwipe: allowsFullSwipe(.leading)) {
                buttons(for: .leading)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: allowsFullSwipe(.trailing)) {
                buttons(for: .trailing)
            }
            .alert("\(entry.author.nick) engellensin mi?", isPresented: $asksToBlock) {
                Button("engelle", role: .destructive) { Task { await blockAuthor() } }
                Button("vazgeç", role: .cancel) {}
            }
            .alert("moderasyon", isPresented: showsBlockResult) {
                Button("tamam", role: .cancel) { blockResult = nil }
            } message: {
                Text(blockResult ?? "")
            }
    }

    private var isOwnEntry: Bool { entry.author.nick == session.username }

    private var showsBlockResult: Binding<Bool> {
        Binding(get: { blockResult != nil }, set: { if !$0 { blockResult = nil } })
    }

    private func allowsFullSwipe(_ edge: EntrySwipeEdge) -> Bool {
        experience.swipes.allowsFullSwipe(
            for: edge,
            isLoggedIn: session.isLoggedIn,
            isOwnEntry: isOwnEntry
        )
    }

    private func buttons(for edge: EntrySwipeEdge) -> some View {
        let actions = experience.swipes.actions(
            for: edge,
            isLoggedIn: session.isLoggedIn,
            isOwnEntry: isOwnEntry
        )
        return ForEach(actions) { action in
            Button { perform(action) } label: {
                Label(label(for: action), systemImage: systemImage(for: action))
            }
            .tint(tint(for: action))
        }
    }

    private func label(for action: EntrySwipeAction) -> String {
        switch action {
        case .favorite where entry.isFavorited: return "favoriden çıkar"
        case .upvote where entry.voteState == .upvoted: return "oyu geri al"
        case .downvote where entry.voteState == .downvoted: return "oyu geri al"
        case .collapse where isCollapsed: return "genişlet"
        default: return action.name
        }
    }

    private func systemImage(for action: EntrySwipeAction) -> String {
        action == .collapse && isCollapsed ? "rectangle.expand.vertical" : action.systemImage
    }

    private func tint(for action: EntrySwipeAction) -> Color {
        switch action {
        case .favorite: return .orange
        case .upvote: return .green
        case .downvote, .blockAuthor: return .red
        case .share, .shareImage: return .blue
        case .none, .copyText, .openAuthor, .collapse: return .gray
        }
    }

    private func perform(_ action: EntrySwipeAction) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        switch action {
        case .none: break
        case .favorite: onFavorite()
        case .upvote: onVote(1)
        case .downvote: onVote(-1)
        case .share: EntrySharing.present([entry.shareURL])
        case .shareImage: EntrySharing.presentScreenshot(of: entry, theme: themeManager.current)
        case .copyText: UIPasteboard.general.string = entry.contentHTML.strippingHTML
        case .openAuthor: onNavigate(.profile(username: entry.author.nick))
        case .blockAuthor: asksToBlock = true
        case .collapse: onToggleCollapse()
        }
    }

    @MainActor
    private func blockAuthor() async {
        do {
            try await EntryService().blockUser(authorId: entry.authorId)
            blockResult = "\(entry.author.nick) engellendi"
        } catch {
            blockResult = error.localizedDescription
        }
    }
}
