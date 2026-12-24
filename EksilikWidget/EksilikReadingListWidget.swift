import SwiftUI
import WidgetKit

/// Topics saved for offline reading, with a check mark for the finished ones.
struct ReadingListContent {
    let items: [WidgetReadingItem]
    let offset: Int
    let slot: String

    var readCount: Int { items.filter(\.isRead).count }

    static let sample = ReadingListContent(
        items: WidgetSample.topics.enumerated().map { index, topic in
            WidgetReadingItem(id: topic.link, title: topic.title, pageCount: 1 + index * 2, isRead: index == 1)
        },
        offset: 0, slot: ""
    )

    static func load(_ services: WidgetServices, _ family: WidgetFamily) async -> ReadingListContent {
        let slot = WidgetServices.slot("reading", family)
        let items = services.shared.readingList
        return ReadingListContent(items: items, offset: services.offset(slot, count: items.count), slot: slot)
    }
}

struct ReadingListWidgetView: View {
    let entry: WidgetContentEntry<ReadingListContent>
    @Environment(\.widgetFamily) private var family

    private var theme: WidgetTheme { entry.theme }
    private var content: ReadingListContent { entry.content }

    var body: some View { layout(for: family) }

    func layout(for family: WidgetFamily) -> some View {
        let rows = family == .systemLarge ? 8 : 3
        let items = Array(content.items.dropFirst(content.offset).prefix(rows))
        return VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(
                title: "okuma listesi", theme: theme,
                detail: content.items.isEmpty ? nil : "\(content.readCount)/\(content.items.count) okundu"
            ) {
                if content.items.count > rows {
                    WidgetPager(
                        slot: content.slot, offset: content.offset, step: rows,
                        count: content.items.count, theme: theme
                    )
                }
            }
            if items.isEmpty {
                Link(destination: WidgetLink.offline()) {
                    WidgetMessage(text: "çevrimdışı kaydettiğin başlıklar burada durur", theme: theme)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { index in
                        if index < items.count { row(items[index]) } else { Color.clear }
                    }
                }
            }
        }
        .widgetSurface(theme)
    }

    private func row(_ item: WidgetReadingItem) -> some View {
        HStack(spacing: 8) {
            Toggle(isOn: item.isRead, intent: MarkReadingItemIntent(itemID: item.id, isRead: !item.isRead)) {
                Text(item.title)
            }
            .toggleStyle(ReadMarkStyle(theme: theme))
            Link(destination: WidgetLink.offline(id: item.id)) {
                HStack(spacing: 8) {
                    Text(item.title)
                        .font(.footnote)
                        .strikethrough(item.isRead)
                        .foregroundStyle(item.isRead ? theme.mutedColor : theme.textColor)
                    Spacer(minLength: 0)
                    Text("\(item.pageCount) sayfa")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(theme.mutedColor)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct ReadMarkStyle: ToggleStyle {
    let theme: WidgetTheme

    func makeBody(configuration: Configuration) -> some View {
        Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 19))
            .foregroundStyle(configuration.isOn ? theme.accentColor : theme.mutedColor)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 30)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .widgetAccentable()
    }
}

struct EksilikReadingListWidget: Widget {
    let kind = "EksilikReadingListWidget"
    static let families: [WidgetFamily] = [.systemMedium, .systemLarge]

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind, intent: EksilikThemeIntent.self,
            provider: WidgetContentProvider(sample: ReadingListContent.sample, content: ReadingListContent.load)
        ) { ReadingListWidgetView(entry: $0) }
            .configurationDisplayName("okuma listesi")
            .description("çevrimdışı kaydettiğin başlıklar; okuduğunu buradan işaretle.")
            .supportedFamilies(Self.families)
            .contentMarginsDisabled()
    }
}
