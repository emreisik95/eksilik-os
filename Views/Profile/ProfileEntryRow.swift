import SwiftUI

struct ProfileEntryRow: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var session: SessionManager
    @ObservedObject var viewModel: UserProfileViewModel
    let entry: UserProfile.ProfileEntry
    let onOpen: (Route) -> Void
    let onOpenImages: ([String], Int) -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Pinned indicator
            if entry.isPinned {
                HStack(spacing: 4) {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                    Text("sabitlenmiş entry")
                        .font(.caption2)
                }
                .foregroundColor(.gray)
            }

            // Topic title
            if !entry.topicTitle.isEmpty {
                RouteLink(route: .entryList(link: entry.topicLink, title: entry.topicTitle)) {
                    Text(entry.topicTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(themeManager.current.accentColor)
                        .multilineTextAlignment(.leading)
                }
            }

            // Entry content
            EntryTextView(
                attributedText: entry.parsedContent,
                onInternalLink: { link in
                    guard let route = Route(internalLink: link) else { return }
                    onOpen(route)
                },
                onImageLink: { link in
                    let image = ImageGalleryPresentation.position(of: link, in: entry.imageURLs)
                    onOpenImages(image.imageURLs, image.index)
                }
            )

            EntryImageStrip(imageURLs: entry.imageURLs) { index in
                onOpenImages(entry.imageURLs, index)
            }

            // Author + date
            HStack(alignment: .bottom) {
                Text(entry.author)
                    .font(.caption.weight(.medium))
                    .foregroundColor(themeManager.current.accentColor)
                Spacer()
                Text(entry.date)
                    .font(.caption2)
                    .foregroundColor(themeManager.current.dateColor)
            }

            actionBar
                .font(.caption)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var actionBar: some View {
        HStack(spacing: 20) {
            // Favorite
            Button {
                Task { await viewModel.toggleFavorite(for: entry) }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: entry.isFavorited ? "star.fill" : "star")
                    if !opensFavoriters { favoriteCount }
                }
                .foregroundColor(entry.isFavorited ? .yellow : .gray)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.isFavorited ? "favoriden çıkar" : "favoriye ekle")
            .accessibilityValue("\(entry.favoriteCount) favori")

            if opensFavoriters {
                Button { onOpen(.entryUsers(.favorites, entryID: entry.id)) } label: {
                    favoriteCount
                        .foregroundColor(entry.isFavorited ? .yellow : .gray)
                        .frame(minWidth: 30, minHeight: 30, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, -14)
                .accessibilityLabel("\(entry.favoriteCount) favori")
                .accessibilityHint("favorileyenleri açar")
            }

            // Vote buttons (only for other users' entries)
            if session.isLoggedIn && entry.author != session.username {
                Button {
                    Task { await viewModel.vote(for: entry, rate: 1) }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: entry.voteState == .upvoted
                            ? "chevron.up.circle.fill"
                            : "chevron.up.circle")
                        if entry.likeCount > 0 {
                            Text("\(entry.likeCount)").font(.caption2)
                        }
                    }
                    .foregroundColor(entry.voteState == .upvoted ? themeManager.current.accentColor : .gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("şükela")
                .accessibilityValue("\(entry.likeCount) şükela")

                Button {
                    Task { await viewModel.vote(for: entry, rate: -1) }
                } label: {
                    Image(systemName: entry.voteState == .downvoted
                        ? "chevron.down.circle.fill"
                        : "chevron.down.circle")
                        .foregroundColor(entry.voteState == .downvoted ? .red : .gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("çok kötü")
            } else if entry.likeCount > 0 {
                likeTally
            }

            if entry.canEdit {
                Button {
                    onOpen(.editEntry(id: entry.id))
                } label: {
                    Image(systemName: "pencil")
                        .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.Entry.edit)
            }

            // Delete (own entries only)
            if entry.author == session.username {
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .foregroundColor(.red.opacity(0.7))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("entry'i sil")
            }

            Spacer()
        }
    }

    private var opensFavoriters: Bool { session.isLoggedIn && entry.favoriteCount > 0 }

    private var favoriteCount: some View {
        Text("\(entry.favoriteCount)").font(.caption2)
    }

    @ViewBuilder
    private var likeTally: some View {
        let label = HStack(spacing: 3) {
            Image(systemName: "chevron.up.circle")
            Text("\(entry.likeCount)").font(.caption2)
        }
        .foregroundColor(.gray)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.likeCount) şükela")
        if session.isLoggedIn && entry.author == session.username {
            Button { onOpen(.entryUsers(.likes, entryID: entry.id)) } label: { label }
                .buttonStyle(.plain)
        } else {
            label
        }
    }
}
