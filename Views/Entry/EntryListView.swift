import SwiftUI

struct EntryListView: View {
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var session: SessionManager
    @EnvironmentObject var preferences: UserPreferences
    @ObservedObject private var experience = ReadingExperienceStore.shared
    @StateObject private var viewModel: EntryListViewModel
    let title: String
    private let onNavigate: @MainActor (Route) -> Void
    @State private var showSearchAlert = false
    @State private var searchKeywords = ""
    @State private var showDownloadOptions = false
    @State private var galleryPresentation: ImageGalleryPresentation?
    @State private var showFilterSwipeOnboarding = false
    @State private var collapsedEntries: Set<String> = []
    @State private var isPullingToRefresh = false
    @AppStorage(EntryListChromePolicy.filterSwipeOnboardingStorageKey)
    private var hasSeenFilterSwipeOnboarding = false

    init(link: String, title: String, onNavigate: @escaping @MainActor (Route) -> Void) {
        _viewModel = StateObject(wrappedValue: EntryListViewModel(link: link))
        self.title = title
        self.onNavigate = onNavigate
    }

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.isLoading && viewModel.entries.isEmpty {
                EntryListSkeletonView()
            } else if let error = viewModel.error, viewModel.entries.isEmpty {
                ErrorView(
                    message: error,
                    showRetry: !error.contains("reklams\u{0131}z")
                ) {
                    Task { await viewModel.loadEntries() }
                }
            } else if viewModel.entries.isEmpty && viewModel.activeFilter != .none {
                VStack(spacing: 12) {
                    Image(systemName: "tray")
                        .font(.title)
                        .foregroundColor(.gray)
                    Text(EntryFilterPresentation.emptyMessage(for: viewModel.activeFilter))
                        .foregroundColor(.gray)
                        .font(.subheadline)
                    Button("tümüne dön") {
                        Task { await viewModel.applyFilter(.none) }
                    }
                    .foregroundColor(themeManager.current.accentColor)
                    .font(.subheadline)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.entries.isEmpty {
                EmptyStateView(message: L10n.Entry.noEntries)
            } else {
                if let page = viewModel.resumePage {
                    ReadingResumeBanner(
                        page: page,
                        onResume: { Task { await viewModel.resumeReading() } },
                        onDismiss: { viewModel.dismissResume() }
                    )
                }
                entryList
            }

            // Always visible: filter bar + pagination
            filterBar

            if viewModel.pagination.totalPages > 1 {
                PaginationView(
                    pagination: viewModel.pagination,
                    onPageChange: { page in Task { await viewModel.goToPage(page) } }
                )
            }
        }
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(themeManager.current.navBarColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar(content: {
            ToolbarItem(placement: .principal) {
                Text(viewModel.title.isEmpty ? title : viewModel.title)
                    .font(preferences.readingFont.font(.subheadline, basePointSize: 15, bold: true))
                    .foregroundColor(themeManager.current.labelColor)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                TopicOptionsMenu(
                    viewModel: viewModel,
                    onDownload: { showDownloadOptions = true },
                    onNavigate: onNavigate
                )
            }
            if session.isLoggedIn {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        Task { await viewModel.toggleTracking() }
                    } label: {
                        Label(
                            viewModel.isTracked ? "takibi bırak" : "başlığı takip et",
                            systemImage: viewModel.isTracked ? "bell.fill" : "bell"
                        )
                        .foregroundColor(viewModel.isTracked ? themeManager.current.accentColor : .gray)
                    }

                    NavigationLink(value: Route.composeEntry(topicLink: viewModel.topicLink)) {
                        Label("entry yaz", systemImage: "square.and.pencil")
                    }
                }
            }
        })
        .alert("başlıkta ara", isPresented: $showSearchAlert) {
            TextField("aranacak kelime...", text: $searchKeywords)
            Button("ara") {
                guard !searchKeywords.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                Task { await viewModel.applyFilter(.search(searchKeywords)) }
            }
            Button("vazgeç", role: .cancel) { }
        }
        .sheet(isPresented: $showDownloadOptions) {
            DownloadOptionsView(
                title: viewModel.title.isEmpty ? title : viewModel.title,
                request: viewModel.offlineRequest,
                totalPages: viewModel.offlineTotalPages
            )
        }
        .sheet(isPresented: $showFilterSwipeOnboarding, onDismiss: {
            hasSeenFilterSwipeOnboarding = true
        }) {
            EntryFilterSwipeOnboardingView {
                hasSeenFilterSwipeOnboarding = true
                showFilterSwipeOnboarding = false
            }
            .presentationDetents([.height(380)])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $galleryPresentation) { presentation in
            ImageLightboxView(presentation: presentation)
        }
        .task {
            if viewModel.entries.isEmpty {
                await viewModel.loadEntries()
            }
            if EntryListChromePolicy.shouldPresentFilterSwipeOnboarding(
                hasSeen: hasSeenFilterSwipeOnboarding
            ) {
                showFilterSwipeOnboarding = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .entryEdited)) { note in
            guard let id = note.object as? String else { return }
            Task { await viewModel.refreshEntry(id: id) }
        }
        .alert(
            "bir şey ters gitti",
            isPresented: Binding(
                get: { viewModel.actionError != nil },
                set: { if !$0 { viewModel.actionError = nil } }
            )
        ) {
            Button("tamam", role: .cancel) {}
        } message: {
            Text(viewModel.actionError ?? "")
        }
    }

}

private extension EntryListView {
    // MARK: - Entries

    private var entryList: some View {
        List {
            ForEach(Array(viewModel.entries.enumerated()), id: \.element.id) { index, entry in
                VStack(spacing: 0) {
                    if let page = viewModel.appendedPageStarts[entry.id] {
                        EntryPageDivider(page: page)
                    }
                    if collapsedEntries.contains(entry.id) {
                        CollapsedEntryRow(entry: entry) { toggleCollapse(entry) }
                    } else {
                        entryRow(entry, index: index)
                    }
                }
                .modifier(EntrySwipeModifier(
                    entry: entry,
                    isCollapsed: collapsedEntries.contains(entry.id),
                    onNavigate: onNavigate,
                    onFavorite: { Task { await viewModel.toggleFavorite(for: entry) } },
                    onVote: { rate in Task { await viewModel.vote(for: entry, rate: rate) } },
                    onToggleCollapse: { toggleCollapse(entry) }
                ))
                .listRowInsets(EdgeInsets())
                .listRowBackground(themeManager.current.backgroundColor)
                .listRowSeparator(.hidden)
            }

            if experience.continuousScrolling && viewModel.pagination.hasNextPage {
                EntryNextPageFooter(
                    isLoading: viewModel.isLoadingNextPage,
                    didFail: viewModel.nextPageFailed,
                    onLoad: { Task { await viewModel.loadNextPage() } }
                )
                .id(viewModel.pagination.currentPage)
                .listRowInsets(EdgeInsets())
                .listRowBackground(themeManager.current.backgroundColor)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        // On the list alone: anywhere higher, the filter bar inherits it and
        // can be pulled down as well.
        .refreshable {
            isPullingToRefresh = true
            await viewModel.loadEntries()
            isPullingToRefresh = false
        }
        .overlay(alignment: .bottom) {
            if viewModel.isLoading && !isPullingToRefresh {
                ProgressView()
                    .padding(8)
                    .background(themeManager.current.cellSecondaryColor, in: Circle())
                    .padding(.bottom, 8)
            }
        }
        .id(EntryListContentIdentity(
            layout: preferences.entryLayoutStyle,
            page: viewModel.firstLoadedPage,
            filter: viewModel.activeFilter
        ))
        .id(viewModel.pageJumpCount)
        .animation(.easeInOut(duration: 0.2), value: preferences.entryLayoutStyle)
    }

    private func toggleCollapse(_ entry: Entry) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if collapsedEntries.remove(entry.id) == nil {
                collapsedEntries.insert(entry.id)
            }
        }
    }

    private func entryRow(_ entry: Entry, index: Int) -> some View {
        EntryRowView(
            entry: entry,
            isEven: index % 2 == 0,
            onNavigate: onNavigate,
            onFavorite: { Task { await viewModel.toggleFavorite(for: entry) } },
            onUpvote: { Task { await viewModel.vote(for: entry, rate: 1) } },
            onDownvote: { Task { await viewModel.vote(for: entry, rate: -1) } },
            onOpenImages: { imageURLs, index in
                galleryPresentation = ImageGalleryPresentation(
                    imageURLs: imageURLs,
                    initialIndex: index
                )
            },
            onDelete: { Task { await viewModel.deleteEntry(id: entry.id) } }
        )
    }

    // MARK: - Filter Bar

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(label: "tümü", icon: "list.bullet", filter: .none)
                filterChip(label: "bugün", icon: "sun.max", filter: .dailyNice)
                sukelaMenu
                filterChip(label: "ekşi şeyler", icon: "drop.fill", filter: .eksiseyler)
                filterChip(label: "linkler", icon: "link", filter: .links)
                filterChip(label: "görseller", icon: "photo", filter: .images)
                filterChip(label: "çaylaklar", icon: "leaf", filter: .caylak)

                if session.isLoggedIn {
                    Button {
                        Task {
                            let username = SessionManager.shared.username ?? ""
                            await viewModel.applyFilter(.author(username))
                        }
                    } label: {
                        filterChipLabel(
                            label: "benimkiler",
                            icon: "person.fill",
                            isActive: { if case .author = viewModel.activeFilter { return true }; return false }()
                        )
                    }
                }

                Button {
                    searchKeywords = ""
                    showSearchAlert = true
                } label: {
                    filterChipLabel(
                        label: "başlıkta ara",
                        icon: "magnifyingglass",
                        isActive: { if case .search = viewModel.activeFilter { return true }; return false }()
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(height: 52)
        .background(themeManager.current.backgroundColor)
    }

    private var sukelaLabel: String {
        switch viewModel.activeFilter {
        case .nice: return "şükela 24 saat"
        case .niceWeek: return "şükela 1 hafta"
        case .niceMonth: return "şükela 1 ay"
        case .nice3Months: return "şükela 3 ay"
        case .niceAllTime: return "şükela tümü"
        default: return "şükela"
        }
    }

    private var sukelaMenu: some View {
        Menu {
            Button("son 24 saat") { Task { await viewModel.applyFilter(.nice) } }
            if session.isPaidMember {
                Button("son 1 hafta") { Task { await viewModel.applyFilter(.niceWeek) } }
                Button("son 1 ay") { Task { await viewModel.applyFilter(.niceMonth) } }
                Button("son 3 ay") { Task { await viewModel.applyFilter(.nice3Months) } }
            }
            Button("tümü") { Task { await viewModel.applyFilter(.niceAllTime) } }
        } label: {
            filterChipLabel(
                label: sukelaLabel,
                icon: "star.fill",
                isActive: [.nice, .niceWeek, .niceMonth, .nice3Months, .niceAllTime].contains(viewModel.activeFilter)
            )
        }
    }

    private func filterChip(label: String, icon: String, filter: EntryFilter) -> some View {
        Button {
            Task { await viewModel.applyFilter(filter) }
        } label: {
            filterChipLabel(label: label, icon: icon, isActive: viewModel.activeFilter == filter)
        }
    }

    @ViewBuilder
    private func filterChipLabel(label: String, icon: String = "", isActive: Bool) -> some View {
        Group {
            if preferences.useIconFilters && !icon.isEmpty {
                Image(systemName: icon)
                    .font(.body.weight(isActive ? .semibold : .regular))
            } else {
                Text(label)
                    .font(.subheadline.weight(isActive ? .semibold : .regular))
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .foregroundColor(isActive
            ? themeManager.current.backgroundColor
            : themeManager.current.labelColor)
        .padding(.horizontal, preferences.useIconFilters && !icon.isEmpty ? 12 : 14)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(isActive
                    ? themeManager.current.accentColor
                    : themeManager.current.cellSecondaryColor)
        )
    }
}
