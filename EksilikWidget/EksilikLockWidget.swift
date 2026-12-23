import SwiftUI
import WidgetKit

/// The popular list for the Lock Screen, one topic at a time.
struct LockContent {
    let items: [WidgetFeedItem]
    let index: Int
    let slot: String

    var item: WidgetFeedItem? { items.indices.contains(index) ? items[index] : nil }
    var nextIndex: Int { items.isEmpty ? 0 : (index + 1) % items.count }

    static let sample = LockContent(items: WidgetSample.topics, index: 0, slot: "")

    static func load(_ services: WidgetServices, _ family: WidgetFamily) async -> LockContent {
        let slot = WidgetServices.slot("lock", family)
        let items = await services.feed(.popular)?.items ?? []
        return LockContent(items: items, index: services.offset(slot, count: items.count), slot: slot)
    }
}

struct LockProvider: TimelineProvider {
    var services = WidgetServices()

    func placeholder(in context: Context) -> WidgetContentEntry<LockContent> {
        WidgetContentEntry(date: services.now(), theme: .dark, content: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (WidgetContentEntry<LockContent>) -> Void) {
        if context.isPreview { return completion(placeholder(in: context)) }
        let family = context.family
        Task { completion(await entry(family)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetContentEntry<LockContent>>) -> Void) {
        let family = context.family
        Task {
            let entry = await entry(family)
            let refresh = entry.date.addingTimeInterval(WidgetServices.refreshInterval)
            completion(Timeline(entries: [entry], policy: .after(refresh)))
        }
    }

    func entry(_ family: WidgetFamily) async -> WidgetContentEntry<LockContent> {
        let content = await LockContent.load(services, family)
        return WidgetContentEntry(date: services.now(), theme: .dark, content: content)
    }
}

struct LockWidgetView: View {
    let entry: WidgetContentEntry<LockContent>
    @Environment(\.widgetFamily) private var family

    private var content: LockContent { entry.content }
    private var destination: URL {
        content.item.map { WidgetLink.item($0, fallback: "gundem") } ?? WidgetLink.feed("gundem")
    }

    var body: some View { layout(for: family) }

    @ViewBuilder
    func layout(for family: WidgetFamily) -> some View {
        switch family {
        case .accessoryInline:
            Label(content.item?.title ?? "ek$ilik gündem", systemImage: "text.bubble")
                .widgetURL(destination)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "text.bubble.fill").font(.system(size: 17))
                    Text(content.item?.metadata ?? "gündem")
                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
                .padding(6)
            }
            .containerBackground(.clear, for: .widget)
            .widgetURL(destination)
            .accessibilityLabel(content.item.map { "gündemin ilk başlığı: \($0.title)" } ?? "gündem")
        default:
            rectangular
        }
    }

    private var rectangular: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text("gündem").bold()
                    if !content.items.isEmpty {
                        Text("\(content.index + 1)/\(content.items.count)").monospacedDigit()
                    }
                }
                .font(.caption2)
                .widgetAccentable()
                Text(content.item?.title ?? "akış şu an yüklenemedi")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .invalidatableContent()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if content.items.count > 1 {
                Button(intent: ShowInWidgetIntent(slot: content.slot, value: content.nextIndex)) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 30)
                        .frame(maxHeight: .infinity)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("sonraki başlık")
            }
        }
        .containerBackground(.clear, for: .widget)
        .widgetURL(destination)
    }
}

struct EksilikLockWidget: Widget {
    let kind = "EksilikLockWidget"
    static let families: [WidgetFamily] = [.accessoryRectangular, .accessoryCircular, .accessoryInline]

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LockProvider()) { LockWidgetView(entry: $0) }
            .configurationDisplayName("kilit ekranında gündem")
            .description("gündem başlıklarını kilit ekranından sırayla çevir.")
            .supportedFamilies(Self.families)
    }
}
