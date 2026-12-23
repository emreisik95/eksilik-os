import SwiftUI
import WidgetKit

/// One topic picked from today's lists, with dice for another.
struct RandomContent {
    let items: [WidgetFeedItem]
    let index: Int
    let slot: String

    var item: WidgetFeedItem? { items.indices.contains(index) ? items[index] : nil }
    /// Never the topic on screen, so the dice always change something.
    var nextIndex: Int {
        guard items.count > 1 else { return 0 }
        return (index + Int.random(in: 1..<items.count)) % items.count
    }

    static let sample = RandomContent(items: WidgetSample.topics, index: 2, slot: "")

    static func load(_ services: WidgetServices, _ family: WidgetFamily) async -> RandomContent {
        let popular = await services.feed(.popular)?.items ?? []
        let today = await services.feed(.today)?.items ?? []
        var seen = Set<String>()
        let items = (popular + today).filter { seen.insert(topicID($0.link)).inserted }
        let slot = WidgetServices.slot("random", family)
        guard !items.isEmpty else { return RandomContent(items: [], index: 0, slot: slot) }
        // A pick lasts until the next refresh; after that the widget rolls by itself.
        let picked = services.choices.value(slot, lifetime: WidgetServices.refreshInterval)
        let period = Int(services.now().timeIntervalSince1970 / WidgetServices.refreshInterval)
        return RandomContent(items: items, index: (picked ?? period * 17) % items.count, slot: slot)
    }

    /// The same topic carries different queries in different lists.
    private static func topicID(_ link: String) -> String {
        link.split(separator: "?").first.map(String.init) ?? link
    }
}

struct RandomWidgetView: View {
    let entry: WidgetContentEntry<RandomContent>
    @Environment(\.widgetFamily) private var family

    private var theme: WidgetTheme { entry.theme }
    private var content: RandomContent { entry.content }

    var body: some View { layout(for: family) }

    @ViewBuilder
    func layout(for family: WidgetFamily) -> some View {
        if let item = content.item {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("rastgele")
                        .font(.footnote.bold())
                        .foregroundStyle(theme.accentColor)
                        .widgetAccentable()
                    Spacer()
                    if let count = item.metadata {
                        Text(family == .systemSmall ? count : "\(count) entry")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(theme.mutedColor)
                    }
                }
                Text(item.title)
                    .font(family == .systemSmall ? .subheadline.bold() : .title3.bold())
                    .foregroundStyle(theme.textColor)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .id(item.id)
                    .transition(.push(from: .bottom))
                    .invalidatableContent()
                Button(intent: ShowInWidgetIntent(slot: content.slot, value: content.nextIndex)) {
                    Label("başka", systemImage: "dice.fill")
                        .font(.footnote.bold())
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .modifier(WidgetCapsule(theme: theme))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("başka bir başlık getir")
            }
            .widgetSurface(theme)
            .widgetURL(WidgetLink.item(item, fallback: "gundem"))
        } else {
            WidgetMessage(text: "başlıklar şu an yüklenemedi", theme: theme)
                .widgetSurface(theme)
        }
    }
}

struct EksilikRandomWidget: Widget {
    let kind = "EksilikRandomWidget"
    static let families: [WidgetFamily] = [.systemSmall, .systemMedium]

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind, intent: EksilikThemeIntent.self,
            provider: WidgetContentProvider(sample: RandomContent.sample, content: RandomContent.load)
        ) { RandomWidgetView(entry: $0) }
            .configurationDisplayName("rastgele başlık")
            .description("zarı at, bugünün başlıklarından biri gelsin.")
            .supportedFamilies(Self.families)
            .contentMarginsDisabled()
    }
}
