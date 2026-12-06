import SwiftUI

@MainActor
final class DeepLinkRouter: ObservableObject {
    @Published var pendingRoute: Route?
    @Published var selectedMainTab: MainTab = .home
    @Published private(set) var homeReselectionToken = 0

    func selectMainTab(_ selection: MainTab) {
        if MainTabReselectionPolicy.shouldResetHome(
            current: selectedMainTab,
            selection: selection
        ) {
            homeReselectionToken &+= 1
        }
        selectedMainTab = selection
    }

    /// Handles eksilik:// deep links from the widget
    /// Format: eksilik://topic?link=/slug--id
    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "eksilik" else { return }

        switch url.host?.lowercased() {
        case "topic":
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let link = components.queryItems?.first(where: { $0.name == "link" })?.value,
               !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                open(.entryList(link: link, title: ""))
            }
        case "entry":
            if url.pathComponents.count == 2, let id = url.pathComponents.last,
               id.utf8.allSatisfy({ (48...57).contains($0) }), !id.isEmpty {
                open(.entryById(id: id))
            }
        case "feed":
            let supportedSources = Set(["gundem", "bugun", "takip", "debe"])
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let source = components.queryItems?.first(where: { $0.name == "source" })?.value,
               supportedSources.contains(source) {
                open(.topicFeed(source: source))
            }
        case "profile":
            if url.pathComponents.count == 2, let username = url.pathComponents.last,
               !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                open(.profile(username: username))
            }
        default:
            break
        }
    }

    func consumeRoute() -> Route? {
        defer { pendingRoute = nil }
        return pendingRoute
    }

    private func open(_ route: Route) {
        selectedMainTab = .home
        pendingRoute = route
    }
}
