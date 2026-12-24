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

        if url.host?.lowercased() == "events" {
            selectMainTab(.events)
        } else if let route = Self.route(for: url) {
            open(route)
        }
    }

    private static func route(for url: URL) -> Route? {
        switch url.host?.lowercased() {
        case "topic":
            return query("link", in: url).map { .entryList(link: $0, title: "") }
        case "entry":
            guard let id = onlyPathComponent(of: url),
                  id.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return .entryById(id: id)
        case "feed":
            guard let source = query("source", in: url),
                  ["gundem", "bugun", "takip", "debe"].contains(source) else { return nil }
            return .topicFeed(source: source)
        case "profile":
            return onlyPathComponent(of: url).map { .profile(username: $0) }
        case "messages":
            return .messageList
        case "offline":
            return offlineRoute(for: url)
        default:
            return nil
        }
    }

    private static func offlineRoute(for url: URL) -> Route? {
        guard url.pathComponents.count > 1 else { return .offlineLibrary }
        guard let id = onlyPathComponent(of: url), id.allSatisfy(\.isHexDigit) else { return nil }
        let saved = WidgetSharedState.shared.readingList.first { $0.id == id }
        return .offlineTopic(id: id, title: saved?.title ?? "")
    }

    private static func query(_ name: String, in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == name }?.value.flatMap(nonBlank)
    }

    private static func onlyPathComponent(of url: URL) -> String? {
        url.pathComponents.count == 2 ? url.pathComponents.last.flatMap(nonBlank) : nil
    }

    private static func nonBlank(_ text: String) -> String? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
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
