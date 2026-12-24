import SwiftUI
import UIKit

struct OfflineTopicView: View {
    let topicID: String
    let title: String

    @StateObject private var viewModel: OfflineTopicReaderViewModel
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var preferences: UserPreferences
    @State private var gallery: ImageGalleryPresentation?
    @State private var showReadOnboarding = false
    @AppStorage("hasSeenOfflineReadSwipeOnboarding") private var hasSeenReadOnboarding = false

    init(topicID: String, title: String, store: OfflineTopicStore = .shared) {
        self.topicID = topicID
        self.title = title
        _viewModel = StateObject(wrappedValue: OfflineTopicReaderViewModel(store: store))
    }

    var body: some View {
        Group {
            if viewModel.isLoading && !viewModel.hasDownloadedEntries {
                EntryListSkeletonView()
            } else if let error = viewModel.error, !viewModel.hasDownloadedEntries {
                ErrorView(message: error) {
                    Task { await load() }
                }
            } else if !viewModel.hasDownloadedEntries {
                EmptyStateView(message: L10n.Entry.noEntries)
            } else if viewModel.visibleEntries.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 42))
                        .foregroundColor(themeManager.current.accentColor)
                    Text("okunmamış entry kalmadı")
                        .font(.headline)
                        .foregroundColor(themeManager.current.labelColor)
                    Button("okunanları göster") {
                        Task { await viewModel.toggleHidingReadEntries() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(themeManager.current.accentColor)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(Array(viewModel.visibleEntries.enumerated()), id: \.element.id) { index, rendered in
                        offlineEntry(rendered, isRead: viewModel.isRead(rendered.id))
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(
                                preferences.entryLayoutStyle.family == .linkedIn
                                    ? themeManager.current.backgroundColor
                                    : (index.isMultiple(of: 2)
                                        ? themeManager.current.cellPrimaryColor
                                        : themeManager.current.cellSecondaryColor)
                            )
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                readToggleButton(rendered)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                readToggleButton(rendered)
                            }
                    }
                }
                .listStyle(.plain)
                .id(preferences.entryLayoutStyle.id)
                .animation(.easeInOut(duration: 0.2), value: preferences.entryLayoutStyle)
            }
        }
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await viewModel.toggleHidingReadEntries() }
                } label: {
                    Image(systemName: viewModel.readState.hidesReadEntries ? "eye.slash.fill" : "eye.slash")
                }
                .disabled(!viewModel.hasDownloadedEntries)
                .accessibilityLabel(
                    viewModel.readState.hidesReadEntries
                        ? "okunan entry'leri göster"
                        : "okunan entry'leri gizle"
                )
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(themeManager.current.accentColor)
                    .accessibilityLabel("çevrimdışı")
            }
        }
        .task {
            await load()
            if viewModel.hasDownloadedEntries && !hasSeenReadOnboarding {
                showReadOnboarding = true
            }
        }
        .sheet(isPresented: $showReadOnboarding, onDismiss: {
            hasSeenReadOnboarding = true
        }) {
            OfflineReadOnboardingView {
                hasSeenReadOnboarding = true
                showReadOnboarding = false
            }
            .presentationDetents([.height(390)])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $gallery) { selection in
            ImageLightboxView(presentation: selection)
        }
    }

    private func load() async {
        await viewModel.load(
            topicID: topicID,
            theme: themeManager.current,
            preferences: preferences
        )
    }

    @ViewBuilder
    func offlineImages(_ rendered: OfflineRenderedEntry) -> some View {
        if !rendered.localImageURLs.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(rendered.localImageURLs.enumerated()), id: \.element) { index, url in
                        LocalFileImage(url: url, contentMode: .fill)
                            .frame(width: offlineImageSize.width, height: offlineImageSize.height)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                openGallery(rendered.localImageURLs, at: index)
                            }
                    }
                }
            }
        }
    }

    func openGallery(_ urls: [URL], at index: Int) {
        gallery = ImageGalleryPresentation(resolvedImageURLs: urls, initialIndex: index)
    }

    private var offlineImageSize: CGSize {
        switch preferences.entryLayoutStyle.family {
        case .xFeed, .minimal, .terminal: return CGSize(width: 140, height: 100)
        case .instagram, .reader: return CGSize(width: 196, height: 146)
        case .linkedIn: return CGSize(width: 184, height: 132)
        default: return CGSize(width: 160, height: 120)
        }
    }

    func offlineStandardMetadata(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        HStack(spacing: 10) {
            offlineAuthor(rendered, isRead: isRead)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(rendered.entry.date)
                Text("#\(rendered.entry.id)")
            }
            .font(.caption2)
            .foregroundColor(themeManager.current.dateColor)
        }
    }

    private func offlineAuthor(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        HStack(spacing: 8) {
            offlineAvatar(rendered, size: offlineAvatarSize)
            offlineAuthorName(rendered, isRead: isRead, font: .subheadline.weight(.medium))
        }
    }

    private var offlineAvatarSize: CGFloat {
        preferences.entryLayoutStyle.family == .instagram || preferences.entryLayoutStyle.family == .linkedIn
            ? 28
            : 24
    }

    @ViewBuilder
    func offlineAvatar(_ rendered: OfflineRenderedEntry, size: CGFloat) -> some View {
        if let avatar = rendered.localAvatarURL {
            LocalFileImage(url: avatar, contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            Circle()
                .fill(themeManager.current.accentColor.opacity(0.14))
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: "person.fill")
                        .font(.system(size: size * 0.42))
                        .foregroundColor(themeManager.current.accentColor)
                }
        }
    }

    func offlineAuthorName(
        _ rendered: OfflineRenderedEntry,
        isRead: Bool,
        font: Font
    ) -> some View {
        HStack(spacing: 5) {
            Text(rendered.entry.authorNick)
                .font(font)
                .foregroundColor(themeManager.current.accentColor)
                .lineLimit(1)
            if isRead {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(themeManager.current.accentColor)
                    .accessibilityLabel("okundu")
            }
        }
    }

    @ViewBuilder
    func offlineLikes(_ rendered: OfflineRenderedEntry) -> some View {
        if let count = rendered.entry.likeCount, count > 0 {
            Label("\(count)", systemImage: "chevron.up")
                .accessibilityLabel("\(count) şükela")
        }
    }

    func offlineSocialLine(_ rendered: OfflineRenderedEntry) -> some View {
        HStack(spacing: 22) {
            Label("\(rendered.entry.favoriteCount)", systemImage: "star")
            offlineLikes(rendered)
            Spacer()
            Image(systemName: "arrow.down.circle")
            Image(systemName: "ellipsis")
        }
        .font(.caption)
        .foregroundColor(themeManager.current.dateColor.opacity(0.75))
        .frame(minHeight: 44)
    }

    func offlineSeparator(height: CGFloat) -> some View {
        Rectangle()
            .fill(themeManager.current.separatorColor.opacity(0.25))
            .frame(height: height)
    }

    var offlineMetadataDivider: some View {
        Rectangle()
            .fill(themeManager.current.separatorColor.opacity(0.14))
            .frame(height: 1)
    }

    private func readToggleButton(_ rendered: OfflineRenderedEntry) -> some View {
        let isRead = viewModel.isRead(rendered.id)
        return Button {
            Task { await viewModel.toggleRead(entryID: rendered.id) }
        } label: {
            Label(
                isRead ? "okunmadı" : "okundu",
                systemImage: isRead ? "arrow.uturn.backward.circle" : "checkmark.circle"
            )
        }
        .tint(isRead ? themeManager.current.accentColor : .green)
    }
}

private struct OfflineReadOnboardingView: View {
    @EnvironmentObject var themeManager: ThemeManager
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "arrow.left.and.right.circle.fill")
                .font(.system(size: 54))
                .foregroundColor(themeManager.current.accentColor)

            VStack(spacing: 8) {
                Text("okuduklarını ayır")
                    .font(.title3.bold())
                    .foregroundColor(themeManager.current.labelColor)
                Text("Bir entry'yi sağa veya sola kaydırarak okundu ya da okunmadı olarak işaretleyebilirsin.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 10) {
                Image(systemName: "eye.slash")
                    .foregroundColor(themeManager.current.accentColor)
                Text("Üstteki göz düğmesi okunan entry'leri gizler.")
                    .font(.footnote)
                    .foregroundColor(themeManager.current.labelColor)
                Spacer()
            }
            .padding(12)
            .background(themeManager.current.cellSecondaryColor, in: RoundedRectangle(cornerRadius: 12))

            Button(action: onDismiss) {
                Text("anladım")
                    .font(.body.weight(.semibold))
                    .foregroundColor(themeManager.current.backgroundColor)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(themeManager.current.accentColor, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(24)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
    }
}

private struct LocalFileImage: View {
    let url: URL
    let contentMode: ContentMode

    var body: some View {
        Group {
            if let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                ZStack {
                    Color.gray.opacity(0.15)
                    Image(systemName: "photo")
                        .foregroundColor(.gray)
                }
            }
        }
        .clipped()
    }
}
