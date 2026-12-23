import SwiftUI
import WidgetKit

/// Four feeds behind tabs that switch without opening the app.
struct TabsContent {
    enum Tab: Int, CaseIterable {
        case popular, today, debe, following

        var source: WidgetFeedSource {
            switch self {
            case .popular: return .popular
            case .today: return .today
            case .debe: return .debe
            case .following: return .following
            }
        }

        var title: String {
            switch self {
            case .popular: return "gündem"
            case .today: return "bugün"
            case .debe: return "debe"
            case .following: return "takip"
            }
        }
    }

    let tab: Tab
    let items: [WidgetFeedItem]
    let offset: Int
    let tabSlot: String
    let listSlot: String

    static let sample = TabsContent(
        tab: .popular, items: WidgetSample.topics, offset: 0, tabSlot: "", listSlot: ""
    )

    static func load(_ services: WidgetServices, _ family: WidgetFamily) async -> TabsContent {
        let tabSlot = WidgetServices.slot("tabs", family)
        let tab = services.choices.value(tabSlot).flatMap(Tab.init) ?? .popular
        let listSlot = WidgetServices.slot("tabs.\(tab.source.rawValue)", family)
        let items = await services.feed(
            tab.source, refreshing: services.choices.takeRefreshRequest(listSlot)
        )?.items ?? []
        return TabsContent(
            tab: tab, items: items, offset: services.offset(listSlot, count: items.count),
            tabSlot: tabSlot, listSlot: listSlot
        )
    }
}

struct TabsWidgetView: View {
    let entry: WidgetContentEntry<TabsContent>
    @Environment(\.widgetFamily) private var family

    private var theme: WidgetTheme { entry.theme }
    private var content: TabsContent { entry.content }

    var body: some View { layout(for: family) }

    func layout(for family: WidgetFamily) -> some View {
        let rows = family == .systemLarge ? 9 : 4
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(TabsContent.Tab.allCases, id: \.rawValue, content: tabButton)
            }
            if content.items.isEmpty {
                WidgetMessage(
                    text: content.tab == .following
                        ? "takip akışı için uygulamada takip sekmesini bir kez aç"
                        : "akış şu an yüklenemedi",
                    theme: theme
                )
            } else {
                WidgetTopicRows(
                    items: Array(content.items.dropFirst(content.offset).prefix(rows)),
                    rowCount: rows, fallback: content.tab.source.rawValue, theme: theme
                )
                .privacySensitive(content.tab == .following)
            }
            if family == .systemLarge {
                HStack {
                    WidgetButton(
                        symbol: "arrow.clockwise", label: "yenile", theme: theme,
                        action: RefreshWidgetIntent(slot: content.listSlot)
                    )
                    Spacer()
                    if !content.items.isEmpty {
                        Text(WidgetPager.range(offset: content.offset, step: rows, count: content.items.count))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(theme.mutedColor)
                    }
                    Spacer()
                    WidgetPager(
                        slot: content.listSlot, offset: content.offset, step: rows,
                        count: content.items.count, theme: theme
                    )
                }
            }
        }
        .widgetSurface(theme)
    }

    private func tabButton(_ tab: TabsContent.Tab) -> some View {
        let isSelected = tab == content.tab
        return Button(intent: ShowInWidgetIntent(slot: content.tabSlot, value: tab.rawValue)) {
            Text(tab.title)
                .font(.caption.weight(isSelected ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 28)
                .modifier(WidgetCapsule(theme: theme, isFilled: isSelected))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct EksilikTabsWidget: Widget {
    let kind = "EksilikTabsWidget"
    static let families: [WidgetFamily] = [.systemMedium, .systemLarge]

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind, intent: EksilikThemeIntent.self,
            provider: WidgetContentProvider(sample: TabsContent.sample, content: TabsContent.load)
        ) { TabsWidgetView(entry: $0) }
            .configurationDisplayName("sekmeli akış")
            .description("gündem, bugün, debe ve takip arasında uygulamayı açmadan geç.")
            .supportedFamilies(Self.families)
            .contentMarginsDisabled()
    }
}
