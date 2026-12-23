import SwiftUI

struct ProfileView: View {
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @StateObject var viewModel: UserProfileViewModel
    @StateObject var navigation = NavigationCoordinator()
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var session: SessionManager
    @Environment(\.openRoute) private var openRoute
    @State var showsMessages = false
    @State var relationToConfirm: ProfileRelation.Kind?
    @State private var entryToDelete: UserProfile.ProfileEntry?
    @State private var galleryPresentation: ImageGalleryPresentation?
    /// The profile tab owns its navigation. A linked profile uses the enclosing stack.
    var isRoot: Bool = false

    init(username: String, isRoot: Bool = false) {
        _viewModel = StateObject(wrappedValue: UserProfileViewModel(username: username))
        self.isRoot = isRoot
    }

    init(viewModel: UserProfileViewModel, isRoot: Bool = false) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.isRoot = isRoot
    }

    var body: some View {
        Group {
            if isRoot {
                RouteNavigationSplitView(coordinator: navigation) {
                    profileSidebar
                } detail: {
                    profileDetail
                }
            } else {
                profilePage
            }
        }
        .task { await viewModel.loadProfile() }
        .onReceive(NotificationCenter.default.publisher(for: .entryEdited)) { note in
            guard let id = note.object as? String else { return }
            Task { await viewModel.refreshEntry(id: id) }
        }
        .modifier(ProfileRelationAlerts(viewModel: viewModel, relationToConfirm: $relationToConfirm))
        .fullScreenCover(item: $galleryPresentation) { presentation in
            ImageLightboxView(presentation: presentation)
        }
        .confirmationDialog("entry'i sil", isPresented: Binding(
            get: { entryToDelete != nil },
            set: { if !$0 { entryToDelete = nil } }
        )) {
            Button("sil", role: .destructive) {
                if let entry = entryToDelete {
                    Task { await viewModel.deleteEntry(id: entry.id) }
                    entryToDelete = nil
                }
            }
            Button(L10n.Entry.cancel, role: .cancel) { entryToDelete = nil }
        }
    }
}

extension ProfileView {
    @ViewBuilder
    func profileState<Content: View>(
        @ViewBuilder content: (UserProfile) -> Content
    ) -> some View {
        if let profile = viewModel.profile {
            content(profile)
        } else if let error = viewModel.error {
            ErrorView(message: error) {
                Task { await viewModel.loadProfile() }
            }
        } else {
            ProfileSkeletonView()
        }
    }

    func compactProfile(_ profile: UserProfile) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                profileHeader(profile)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                Divider().overlay(themeManager.current.separatorColor)
                tabPicker
                Divider().overlay(themeManager.current.separatorColor)
                profileEntries(profile)
            }
        }
        .refreshable { await viewModel.refreshProfile() }
    }

    @ViewBuilder
    func profileEntries(_ profile: UserProfile) -> some View {
        if viewModel.isLoadingEntries && profile.entries.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text("entry'ler yükleniyor")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else if profile.entries.isEmpty {
            Text(L10n.Entry.noEntries)
                .foregroundColor(.gray)
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(profile.entries) { entry in
                    ProfileEntryRow(
                        viewModel: viewModel,
                        entry: entry,
                        onOpen: open,
                        onOpenImages: openLightbox(images:index:),
                        onDelete: { entryToDelete = entry }
                    )
                    Divider().overlay(themeManager.current.separatorColor)
                }

                if viewModel.hasMoreEntries {
                    Button {
                        Task { await viewModel.loadMoreEntries() }
                    } label: {
                        if viewModel.isLoadingMore {
                            ProgressView().padding()
                        } else {
                            Text("daha fazla göster")
                                .font(.subheadline)
                                .foregroundColor(themeManager.current.accentColor)
                                .padding()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Header

    @ViewBuilder
    func profileHeader(_ profile: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            profileIdentity(profile)
            profileBadges(profile)
            profileStats(profile)
            followButton(profile)
            profileExtraLinks(profile)
            profileJoinDate(profile)
        }
    }

    private func profileIdentity(_ profile: UserProfile) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if profile.isVerified {
                    Label("doğrulanmış yazar", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(themeManager.current.accentColor)
                }
                if let bio = profile.bio, !bio.isEmpty {
                    Text(bio).font(.subheadline).foregroundColor(.gray)
                }
            }
            Spacer()
            if let avatarURL = profile.avatarURL {
                CachedRemoteImage(url: avatarURL)
                    .frame(width: 70, height: 70)
                    .clipShape(Circle())
                    .contentShape(Circle())
                    .onTapGesture { openLightbox(images: [avatarURL], index: 0) }
            }
        }
    }

    @ViewBuilder
    private func profileBadges(_ profile: UserProfile) -> some View {
        if !profile.badges.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(profile.badges.enumerated()), id: \.offset) { index, badge in
                        CachedRemoteImage(url: badge.imageURL, contentMode: .fit, showsRetry: false)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                openLightbox(images: profile.badges.map(\.imageURL), index: index)
                            }
                    }
                }
            }
        }
    }

    private func profileStats(_ profile: UserProfile) -> some View {
        HStack(spacing: 8) {
            profileStat(value: profile.entryCount, label: "entry")
            profileStat(
                value: profile.followerCount,
                label: "takipçi",
                path: profile.followerLink,
                destinationTitle: "takipçiler"
            )
            profileStat(
                value: profile.followingCount,
                label: "takip",
                path: profile.followingLink,
                destinationTitle: "takip ettikleri"
            )
        }
    }

    @ViewBuilder
    private func profileJoinDate(_ profile: UserProfile) -> some View {
        if let joinDate = profile.joinDate {
            Label(joinDate, systemImage: "calendar")
                .font(.caption2)
                .foregroundColor(.gray)
        }
    }

    @ViewBuilder
    private func profileStat(
        value: Int,
        label: String,
        path: String? = nil,
        destinationTitle: String = ""
    ) -> some View {
        if let path {
            RouteLink(route: .profileConnections(path: path, title: destinationTitle)) {
                profileStatLabel(value: value, label: label, isActionable: true)
            }
            .buttonStyle(.plain)
        } else {
            profileStatLabel(value: value, label: label, isActionable: false)
        }
    }

    private func profileStatLabel(value: Int, label: String, isActionable: Bool) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                Text("\(value)")
                    .font(.headline)
                if isActionable {
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold())
                }
            }
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .foregroundColor(isActionable ? themeManager.current.accentColor : themeManager.current.labelColor)
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(themeManager.current.cellPrimaryColor)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Tab Picker

    private var tabPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(UserProfileViewModel.ProfileTab.allCases, id: \.self) { tab in
                    Button {
                        selectTab(tab)
                    } label: {
                        Text(tab.title)
                            .font(.subheadline.weight(viewModel.selectedTab == tab ? .semibold : .regular))
                            .foregroundColor(viewModel.selectedTab == tab ? themeManager.current.accentColor : .gray)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                }

                // Stats dropdown
                statsMenu {
                    HStack(spacing: 4) {
                        Text(L10n.Profile.stats)
                            .font(.subheadline)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .foregroundColor(.gray)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    /// The profile tab is outside its own navigation stack, so it cannot read
    /// the stack's `openRoute`.
    private func open(_ route: Route) {
        if isRoot {
            if horizontalSizeClass == .regular {
                navigation.show(route)
            } else {
                navigation.push(route)
            }
        } else {
            openRoute?(route)
        }
    }

    private func openLightbox(images: [String], index: Int) {
        galleryPresentation = ImageGalleryPresentation(imageURLs: images, initialIndex: index)
    }
}
