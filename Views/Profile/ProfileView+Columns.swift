import SwiftUI

extension ProfileView {
    private var profileTitle: String {
        viewModel.profile?.nick ?? viewModel.username
    }

    @ViewBuilder
    var profileSidebar: some View {
        if showsMessages {
            MessageListView()
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button {
                            navigation.popToRoot()
                            showsMessages = false
                        } label: {
                            Label("profil", systemImage: "chevron.left")
                        }
                    }
                }
        } else {
            profileState { profile in
                if horizontalSizeClass == .regular {
                    profileOptions(profile)
                } else {
                    compactProfile(profile)
                }
            }
            .background(themeManager.current.backgroundColor.ignoresSafeArea())
            .navigationTitle(profileTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { profileActionsMenu }
            }
            .modifier(ProfileMessageToolbarModifier {
                if horizontalSizeClass == .regular {
                    navigation.popToRoot()
                    showsMessages = true
                } else {
                    navigation.push(.messageList)
                }
            })
        }
    }

    var profileDetail: some View {
        Group {
            if showsMessages {
                EmptyStateView(message: "okumak için bir konuşma seç")
            } else if let profile = viewModel.profile {
                ScrollView {
                    profileEntries(profile)
                }
                .navigationTitle(viewModel.selectedTab.title)
                .navigationBarTitleDisplayMode(.inline)
                .refreshable { await viewModel.refreshProfile() }
            }
        }
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
    }

    var profilePage: some View {
        profileState { profile in
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    profileOptions(profile)
                        .frame(width: 248)
                    Divider().overlay(themeManager.current.separatorColor)
                    ScrollView {
                        profileEntries(profile)
                    }
                    .frame(minWidth: 380, maxWidth: .infinity)
                    .refreshable { await viewModel.refreshProfile() }
                }
                compactProfile(profile)
            }
        }
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle(profileTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { profileActionsMenu }
        }
    }

    private func profileOptions(_ profile: UserProfile) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                profileHeader(profile)
                    .padding(.bottom, 8)
                Divider().overlay(themeManager.current.separatorColor)

                ForEach(UserProfileViewModel.ProfileTab.allCases, id: \.self) { tab in
                    let isSelected = viewModel.selectedTab == tab
                    Button {
                        selectTab(tab)
                    } label: {
                        profileOptionLabel(tab.title, selected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
                statsMenu {
                    profileOptionLabel(L10n.Profile.stats, selected: false, chevron: "chevron.down")
                }
            }
            .padding(16)
        }
        .refreshable { await viewModel.refreshProfile() }
    }

    private func profileOptionLabel(_ title: String, selected: Bool, chevron: String? = nil) -> some View {
        HStack {
            Text(title).font(.subheadline.weight(selected ? .semibold : .regular))
            Spacer(minLength: 8)
            if let chevron {
                Image(systemName: chevron).font(.caption)
            }
        }
        .foregroundColor(selected ? themeManager.current.accentColor : themeManager.current.labelColor)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(selected ? themeManager.current.cellSecondaryColor : .clear, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
    }

    func selectTab(_ tab: UserProfileViewModel.ProfileTab) {
        navigation.popToRoot()
        Task { await viewModel.selectTab(tab) }
    }

    func statsMenu<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        Menu {
            ForEach(viewModel.statsOptions, id: \.1) { option in
                Button(option.0) {
                    navigation.popToRoot()
                    Task { await viewModel.loadStatsFilter(option.1) }
                }
            }
        } label: {
            label()
        }
    }
}
