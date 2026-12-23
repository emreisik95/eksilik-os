import SwiftUI

struct ProfileBadgesView: View {
    let username: String
    var service = UserService()

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var badges: ProfileBadges?
    @State private var error: String?

    var body: some View {
        Group {
            if let badges {
                if badges.isEmpty {
                    EmptyStateView(message: "henüz rozeti yok")
                } else {
                    content(badges)
                }
            } else if let error {
                ErrorView(message: error) {
                    Task { await load() }
                }
            } else {
                SearchResultsSkeletonView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle("rozetler")
        .navigationBarTitleDisplayMode(.inline)
        .task { if badges == nil { await load() } }
    }

    private func content(_ badges: ProfileBadges) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                section("öne çıkardıkları", badges.featured)
                section("bütün rozetler", badges.all)
            }
            .padding(16)
        }
        .refreshable { await load() }
    }

    @ViewBuilder
    private func section(_ title: String, _ badges: [UserBadge]) -> some View {
        if !badges.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SearchSectionHeader(title: title, count: badges.count)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12, alignment: .top)], spacing: 16) {
                    ForEach(badges) { badge in
                        if let route = badge.link.flatMap(Route.init(internalLink:)) {
                            RouteLink(route: route) { cell(badge) }
                                .buttonStyle(.plain)
                        } else {
                            cell(badge)
                        }
                    }
                }
            }
        }
    }

    private func cell(_ badge: UserBadge) -> some View {
        VStack(spacing: 6) {
            if let imageURL = badge.imageURL {
                CachedRemoteImage(url: imageURL, contentMode: .fit, showsRetry: false)
                    .frame(width: 56, height: 56)
            } else {
                Image(systemName: "rosette")
                    .font(.system(size: 34))
                    .foregroundColor(themeManager.current.accentColor)
                    .frame(width: 56, height: 56)
            }
            Text(badge.name)
                .font(.caption.weight(.semibold))
                .foregroundColor(themeManager.current.labelColor)
            if !badge.detail.isEmpty, badge.detail != badge.name {
                Text(badge.detail)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        error = nil
        do {
            badges = try await service.fetchBadges(username: username)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
