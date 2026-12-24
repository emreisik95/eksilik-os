import SwiftUI
import WidgetKit

struct TopicEntry: TimelineEntry {
    let date: Date
    let topics: [WidgetFeedItem]
    let source: WidgetSource
    let theme: WidgetTheme
    let username: String?
    var offset = 0
    var slot = ""

    var isPrivacySensitive: Bool { source == .following }

    /// The provider explains an empty list in a row that leads nowhere.
    var message: String? {
        guard let first = topics.first, first.link.isEmpty else { return nil }
        return first.title
    }

    static let placeholder = TopicEntry(
        date: Date(), topics: WidgetSample.topics, source: .gundem, theme: .dark, username: nil
    )
}

struct TopicsProvider: AppIntentTimelineProvider {
    var services = WidgetServices()

    func placeholder(in context: Context) -> TopicEntry {
        .placeholder
    }

    func snapshot(for intent: EksilikWidgetIntent, in context: Context) async -> TopicEntry {
        await snapshot(for: intent, isPreview: context.isPreview, family: context.family)
    }

    func snapshot(
        for intent: EksilikWidgetIntent, isPreview: Bool, family: WidgetFamily = .systemMedium
    ) async -> TopicEntry {
        if isPreview { return .placeholder }
        return await fetchEntry(for: intent, family: family)
    }

    func timeline(for intent: EksilikWidgetIntent, in context: Context) async -> Timeline<TopicEntry> {
        await timeline(for: intent, family: context.family)
    }

    func timeline(
        for intent: EksilikWidgetIntent, family: WidgetFamily = .systemMedium
    ) async -> Timeline<TopicEntry> {
        let entry = await fetchEntry(for: intent, family: family)
        return Timeline(
            entries: [entry],
            policy: .after(entry.date.addingTimeInterval(WidgetServices.refreshInterval))
        )
    }

    private func fetchEntry(for intent: EksilikWidgetIntent, family: WidgetFamily) async -> TopicEntry {
        let nick = (intent.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = ["feed", intent.source.rawValue, intent.source == .user ? nick : ""]
            .filter { !$0.isEmpty }.joined(separator: ".")
        let slot = WidgetServices.slot(name, family)
        let topics = await topics(
            for: intent.source, nick: nick, refreshing: services.choices.takeRefreshRequest(slot)
        )
        return TopicEntry(
            date: services.now(),
            topics: topics.isEmpty ? [emptyItem(for: intent.source, nick: nick)] : topics,
            source: intent.source,
            theme: intent.theme,
            username: intent.username,
            offset: services.offset(slot, count: topics.count),
            slot: slot
        )
    }

    private func topics(for source: WidgetSource, nick: String, refreshing: Bool) async -> [WidgetFeedItem] {
        switch source {
        case .gundem: return await services.feed(.popular, refreshing: refreshing)?.items ?? []
        case .bugun: return await services.feed(.today, refreshing: refreshing)?.items ?? []
        case .following: return await services.feed(.following)?.items ?? []
        case .debe: return await services.feed(.debe, refreshing: refreshing)?.items ?? []
        case .caylaklar:
            return await services.topics(
                path: "/basliklar/caylaklar/bugun", key: "caylaklar", refreshing: refreshing
            )
        case .user:
            let segment = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
            guard !nick.isEmpty, let encoded = nick.addingPercentEncoding(withAllowedCharacters: segment) else {
                return []
            }
            return await services.topics(
                path: "/biri/\(encoded)", key: "user.\(nick)", refreshing: refreshing,
                parse: WidgetHTMLParser.parseUserEntries
            )
        }
    }

    private func emptyItem(for source: WidgetSource, nick: String) -> WidgetFeedItem {
        let message: String
        switch source {
        case .following: message = "takip akışı için uygulamayı bir kez aç"
        case .user where nick.isEmpty: message = "kullanıcı adı giriniz"
        default: message = "akış şu an yüklenemedi"
        }
        return WidgetFeedItem(title: message, subtitle: nil, metadata: nil, link: "")
    }
}

private enum WidgetHTMLParser {
    static func parseUserEntries(html: String) -> [WidgetFeedItem] {
        guard let quickIndex = html.range(of: "quick-index", options: .caseInsensitive) else {
            return WidgetFeedParser.parseTopics(html: html)
        }
        let section = String(html[quickIndex.lowerBound...])
        return Array(WidgetFeedParser.parseTopics(html: "topic-list \(section)").prefix(10))
    }
}
