import SwiftUI

struct RootView: View {
    @StateObject private var themeManager = ThemeManager()
    @StateObject private var session = SessionManager.shared
    @StateObject private var blockedStore = BlockedTopicStore()
    @StateObject private var preferences = UserPreferences()
    @StateObject private var deepLinkRouter = DeepLinkRouter()
    /// Lives above the content, so a link that starts the app is already on the
    /// path when the home screen is built.
    @StateObject private var homeNavigation = NavigationCoordinator()
    @ObservedObject private var onboarding = OnboardingState.shared
    @State private var isReady = false
    @State private var didFail = false

    var body: some View {
        ZStack {
            if isReady, onboarding.isPending {
                OnboardingView {
                    withAnimation { onboarding.finish() }
                }
                .transition(.opacity)
            }

            if isReady, !onboarding.isPending {
                ContentView(homeNavigation: homeNavigation)
                    .transition(.opacity)
                    .overlay(alignment: .top) {
                        if didFail {
                            HStack(spacing: 8) {
                                Image(systemName: "wifi.slash")
                                Text("bağlantı yok — çevrimdışı içerikler kullanılabilir")
                                    .font(.caption)
                                Button(L10n.Common.retry) {
                                    didFail = false
                                    Task { await doBootstrap() }
                                }
                                .font(.caption.bold())
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.82), in: Capsule())
                            .padding(.top, 8)
                        }
                    }
            }

            if !isReady {
                ZStack {
                    Color(red: 51/255, green: 51/255, blue: 51/255).ignoresSafeArea()

                    GeometryReader { geo in
                        Image("splash")
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                    .ignoresSafeArea()

                    if didFail {
                        VStack(spacing: 16) {
                            Image(systemName: "wifi.slash")
                                .font(.largeTitle)
                                .foregroundColor(.gray)
                            Text(L10n.Common.couldNotConnect)
                                .foregroundColor(.white)
                            Button(L10n.Common.retry) {
                                didFail = false
                                Task { await doBootstrap() }
                            }
                            .buttonStyle(.bordered)
                            .tint(themeManager.current.accentColor)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.7))
                    }
                }
                .transition(.opacity)
            }
        }
        .environmentObject(themeManager)
        .environmentObject(session)
        .environmentObject(blockedStore)
        .environmentObject(preferences)
        .environmentObject(deepLinkRouter)
        .preferredColorScheme(themeManager.current.colorScheme)
        .sharingWithWidgets(themeManager.current)
        .onOpenURL { open($0) }
        .onReceive(QuickActionCenter.shared.$pendingURL.receive(on: RunLoop.main)) { _ in
            if let url = QuickActionCenter.shared.consume() { open(url) }
        }
        .task { await bootstrapWithOfflineFallback() }
    }

    private func open(_ url: URL) {
        deepLinkRouter.handle(url)
        if let route = deepLinkRouter.consumeRoute() {
            homeNavigation.show(route)
        }
    }

    private func bootstrapWithOfflineFallback() async {
        let bootstrapTask = Task { await doBootstrap() }
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        if !isReady {
            withAnimation { isReady = true }
        }
        await bootstrapTask.value
    }

    private func doBootstrap() async {
        let success = await WebViewFetcher.shared.bootstrap()
        withAnimation {
            isReady = true
            didFail = !success
        }
    }
}
