import SwiftUI
import WidgetKit

/// One of yesterday's best entries at a time, with its opening lines.
struct DebeContent {
    let items: [WidgetFeedItem]
    let index: Int
    let text: WidgetEntryText?
    let slot: String

    var item: WidgetFeedItem? { items.indices.contains(index) ? items[index] : nil }

    static let sample = DebeContent(
        items: WidgetSample.topics, index: 0,
        text: WidgetEntryText(
            title: "sabah kahvesi",
            text: "günün ilk işi değil, günün ilk molasıdır. fincan ısınırken pencereden bakılan beş dakika, "
                + "bütün günün en sessiz beş dakikasıdır. acele içilirse kahve, beklenerek içilirse sabah olur.",
            author: "ekşi yazarı"
        ),
        slot: ""
    )

    static func load(_ services: WidgetServices, _ family: WidgetFamily) async -> DebeContent {
        let slot = WidgetServices.slot("debe", family)
        let items = await services.feed(
            .debe, refreshing: services.choices.takeRefreshRequest(slot)
        )?.items ?? []
        let index = services.offset(slot, count: items.count)
        let text = items.indices.contains(index) ? await services.entry(link: items[index].link) : nil
        return DebeContent(items: items, index: index, text: text, slot: slot)
    }
}

struct DebeWidgetView: View {
    let entry: WidgetContentEntry<DebeContent>
    @Environment(\.widgetFamily) private var family

    private var theme: WidgetTheme { entry.theme }
    private var content: DebeContent { entry.content }

    var body: some View { layout(for: family) }

    func layout(for family: WidgetFamily) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(
                title: "debe", theme: theme,
                detail: content.items.isEmpty ? nil : "\(content.index + 1)/\(content.items.count)"
            ) {
                WidgetPager(
                    slot: content.slot, offset: content.index, step: 1,
                    count: content.items.count, theme: theme
                )
            }
            if let item = content.item {
                Link(destination: WidgetLink.item(item, fallback: "debe")) {
                    VStack(alignment: .leading, spacing: family == .systemLarge ? 8 : 4) {
                        Text(item.title)
                            .font(family == .systemLarge ? .headline : .subheadline.bold())
                            .foregroundStyle(theme.textColor)
                            .lineLimit(family == .systemLarge ? 3 : 1)
                        if let text = content.text {
                            Text(text.text)
                                .font(family == .systemLarge ? .subheadline : .footnote)
                                .foregroundStyle(theme.textColor.opacity(0.85))
                                .frame(maxHeight: .infinity, alignment: .top)
                            if family == .systemLarge, let author = text.author {
                                Text(author)
                                    .font(.caption)
                                    .foregroundStyle(theme.accentColor)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .id(item.id)
                .transition(.push(from: .trailing))
                .invalidatableContent()
            } else {
                WidgetMessage(text: "debe şu an yüklenemedi", theme: theme)
            }
        }
        .widgetSurface(theme)
    }
}

struct EksilikDebeWidget: Widget {
    let kind = "EksilikDebeWidget"
    static let families: [WidgetFamily] = [.systemMedium, .systemLarge]

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind, intent: EksilikThemeIntent.self,
            provider: WidgetContentProvider(sample: DebeContent.sample, content: DebeContent.load)
        ) { DebeWidgetView(entry: $0) }
            .configurationDisplayName("debe vitrini")
            .description("dünün en beğenilen entry'lerini tek tek çevir, ilk satırlarını oku.")
            .supportedFamilies(Self.families)
            .contentMarginsDisabled()
    }
}
