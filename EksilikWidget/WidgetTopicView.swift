import SwiftUI
import WidgetKit

struct WidgetTopicView: View {
    let entry: TopicEntry

    @Environment(\.widgetFamily) var family

    private var theme: WidgetTheme { entry.theme }

    var sourceLabel: String {
        switch entry.source {
        case .gundem: return "gündem"
        case .bugun: return "bugün"
        case .following: return "takip"
        case .debe: return "debe"
        case .caylaklar: return "çaylaklar"
        case .user: return entry.username ?? "kullanıcı"
        }
    }

    var body: some View {
        content(for: family)
    }

    func content(for family: WidgetFamily) -> some View {
        Group {
            switch family {
            case .systemSmall: smallView
            case .systemLarge: listView(limit: WidgetPresentationPolicy.topicLimit(for: .large))
            default: listView(limit: WidgetPresentationPolicy.topicLimit(for: .medium))
            }
        }
        .privacySensitive(entry.isPrivacySensitive)
    }

    /// Links are ignored in this family, so the whole widget opens the topic on it.
    private var smallView: some View {
        let topic = entry.topics.dropFirst(entry.offset).first
        return VStack(alignment: .leading, spacing: 6) {
            Text(sourceLabel)
                .font(.footnote.bold())
                .foregroundStyle(theme.accentColor)
                .lineLimit(1)
                .widgetAccentable()
            Text(topic?.title ?? "")
                .font(.subheadline.weight(.semibold))
                .lineLimit(WidgetPresentationPolicy.titleLineLimit(for: .small))
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .foregroundStyle(entry.message == nil ? theme.textColor : theme.mutedColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .id(topic?.id)
                .transition(.push(from: .trailing))
                .invalidatableContent()
            if entry.message == nil {
                HStack(spacing: 6) {
                    Text(topic?.metadata ?? "")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(theme.mutedColor)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    pager(step: 1)
                }
            } else if entry.source != .following {
                refreshButton
            }
        }
        .widgetSurface(theme)
        .widgetURL(topic.map(deepLink))
    }

    private func listView(limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetHeader(title: sourceLabel, theme: theme, detail: range(step: limit)) {
                if entry.source != .following { refreshButton }
                if entry.message == nil { pager(step: limit) }
            }
            if let message = entry.message {
                Link(destination: feedDeepLink) { WidgetMessage(text: message, theme: theme) }
            } else {
                WidgetTopicRows(
                    items: Array(entry.topics.dropFirst(entry.offset).prefix(limit)),
                    rowCount: limit, fallback: feedSource, theme: theme
                )
            }
        }
        .widgetSurface(theme)
    }

    private var refreshButton: some View {
        WidgetButton(
            symbol: "arrow.clockwise", label: "yenile", theme: theme,
            action: RefreshWidgetIntent(slot: entry.slot)
        )
    }

    private func pager(step: Int) -> some View {
        WidgetPager(
            slot: entry.slot, offset: entry.offset, step: step, count: entry.topics.count, theme: theme
        )
    }

    private func range(step: Int) -> String? {
        guard entry.message == nil else { return nil }
        return WidgetPager.range(offset: entry.offset, step: step, count: entry.topics.count)
    }

    func deepLink(for topic: WidgetFeedItem) -> URL {
        WidgetLink.item(topic, fallback: feedSource)
    }

    private var feedDeepLink: URL { WidgetLink.feed(feedSource) }

    /// Feeds without a screen of their own open the closest one.
    private var feedSource: String {
        switch entry.source {
        case .gundem, .user: return "gundem"
        case .bugun, .caylaklar: return "bugun"
        case .following: return "takip"
        case .debe: return "debe"
        }
    }
}
