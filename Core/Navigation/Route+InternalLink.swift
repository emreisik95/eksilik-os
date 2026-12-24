import SwiftUI

extension Route {
    /// The in-app screen for a link inside an entry, or nil when it is not a
    /// sözlük page the app can show.
    init?(internalLink link: String) {
        switch InternalLinkPolicy.destination(for: link) {
        case .topicLookup(let query):
            guard let lookupLink = InternalLinkPolicy.topicLookupLink(for: query) else { return nil }
            self = .entryList(link: lookupLink, title: query)
        case .topic(let link):
            self = .entryList(link: link, title: "")
        case .profile(let username):
            self = .profile(username: username)
        case .entry(let id):
            self = .entryById(id: id)
        case nil:
            return nil
        }
    }
}

extension Route {
    init?(statistics link: StatisticsSection.Link) {
        if link.path == "/debe" {
            self = .topicFeed(source: "debe")
        } else if link.path.hasPrefix("/istatistik/") {
            self = .statistics(path: link.path, title: link.title)
        } else {
            self.init(internalLink: link.path)
        }
    }

    init?(statistics target: StatisticsPage.Target) {
        switch target {
        case .entry(let id): self = .entryById(id: id)
        case .link(let link): self.init(internalLink: link)
        }
    }
}

private struct OpenRouteKey: EnvironmentKey {
    static let defaultValue: (@MainActor (Route) -> Void)? = nil
}

extension EnvironmentValues {
    /// Opens a route in the surrounding navigation, for taps that are not a
    /// `RouteLink`, such as links inside entry text.
    var openRoute: (@MainActor (Route) -> Void)? {
        get { self[OpenRouteKey.self] }
        set { self[OpenRouteKey.self] = newValue }
    }
}
