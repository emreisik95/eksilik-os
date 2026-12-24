import SwiftUI

struct ContentView: View {
    let homeNavigation: NavigationCoordinator
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var session: SessionManager
    @EnvironmentObject private var deepLinkRouter: DeepLinkRouter
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var eventsNavigation = NavigationCoordinator()
    @ObservedObject private var unread = UnreadMonitor.shared

    var body: some View {
        TabView(selection: mainTabSelection) {
            ForEach(MainTab.visibleTabs(isLoggedIn: session.isLoggedIn)) { tab in
                tabContent(for: tab)
                    // The tab bar takes its own token; screens inside keep the accent.
                    .tint(themeManager.current.accentColor)
                    .tabItem {
                        Label(tabTitle(for: tab), systemImage: tab.systemImage)
                    }
                    .tag(tab)
                    .badge(
                        MessageNotificationPolicy.badgeValue(
                            for: tab,
                            hasUnreadMessages: session.hasUnreadMessages,
                            hasUnreadEvents: session.hasUnreadEvents
                        ) ?? 0
                    )
            }
        }
        .tint(themeManager.current.tabBarTintColor)
        .unreadPermissionAlert(unread)
        .task(id: UnreadPolling(scenePhase: scenePhase, isLoggedIn: session.isLoggedIn)) {
            await pollUnread()
        }
    }

    private var mainTabSelection: Binding<MainTab> {
        Binding(
            get: {
                // A notification can name a tab that a signed-out app does not show.
                let tab = deepLinkRouter.selectedMainTab
                return MainTab.visibleTabs(isLoggedIn: session.isLoggedIn).contains(tab) ? tab : .home
            },
            set: { deepLinkRouter.selectMainTab($0) }
        )
    }

    @ViewBuilder
    private func tabContent(for tab: MainTab) -> some View {
        switch tab {
        case .home:
            HomeTabView(nav: homeNavigation)
        case .search:
            SearchView()
        case .events:
            eventsTab
        case .profile:
            profileTab
        case .settings:
            SettingsView()
        }
    }

    private func tabTitle(for tab: MainTab) -> String {
        if tab == .profile, !session.isLoggedIn {
            return L10n.Auth.login
        }
        return tab.title
    }

    private func pollUnread() async {
        guard session.isLoggedIn else { return }
        if scenePhase == .background { unread.scheduleBackgroundRefresh() }
        while scenePhase == .active, !Task.isCancelled {
            await unread.refresh()
            try? await Task.sleep(nanoseconds: 120_000_000_000)
        }
    }

    private var eventsTab: some View {
        RouteNavigationSplitView(coordinator: eventsNavigation) {
            EventsView()
        } detail: {
            EmptyStateView(message: "okumak için bir başlık seç")
        }
    }

    @ViewBuilder
    private var profileTab: some View {
        if session.isLoggedIn, let username = session.username, !username.isEmpty {
            ProfileView(username: username, isRoot: true)
        } else {
            RouteNavigationStack {
                VStack(spacing: 16) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 48))
                        .foregroundColor(.gray)
                    NavigationLink(value: Route.login) {
                        Text(L10n.Auth.login)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal, 32)
                            .padding(.vertical, 10)
                            .background(themeManager.current.accentColor)
                            .cornerRadius(10)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(themeManager.current.backgroundColor.ignoresSafeArea())
                .navigationTitle(L10n.Auth.login)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}

private struct UnreadPolling: Equatable {
    let scenePhase: ScenePhase
    let isLoggedIn: Bool
}
