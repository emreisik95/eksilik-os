import SwiftUI
import WidgetKit

struct QuickAccessEntry: TimelineEntry {
    let date: Date
}

struct QuickAccessProvider: TimelineProvider {
    var now: () -> Date = Date.init

    var entry: QuickAccessEntry { QuickAccessEntry(date: now()) }
    var timeline: Timeline<QuickAccessEntry> { Timeline(entries: [entry], policy: .never) }

    func placeholder(in context: Context) -> QuickAccessEntry {
        entry
    }

    func getSnapshot(in context: Context, completion: @escaping (QuickAccessEntry) -> Void) {
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickAccessEntry>) -> Void) {
        completion(timeline)
    }
}

struct QuickAccessView: View {
    static let shortcuts = [
        (title: "gündem", symbol: "text.line.first.and.arrowtriangle.forward", source: "gundem"),
        (title: "takip", symbol: "person.2", source: "takip"),
        (title: "debe", symbol: "star", source: "debe"),
        (title: "bugün", symbol: "calendar", source: "bugun"),
    ]

    @Environment(\.widgetFamily) private var family

    var body: some View {
        layout(for: family)
    }

    func layout(for family: WidgetFamily) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ek$ilik")
                .font(.caption.bold())
                .foregroundStyle(Color(red: 102 / 255, green: 180 / 255, blue: 63 / 255))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Self.shortcuts, id: \.source) { shortcut in
                    // The small widget ignores links, but not buttons.
                    if family == .systemSmall {
                        Button(intent: OpenFeedIntent(source: shortcut.source)) {
                            label(title: shortcut.title, symbol: shortcut.symbol)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Link(destination: Self.deepLink(source: shortcut.source)) {
                            label(title: shortcut.title, symbol: shortcut.symbol)
                        }
                    }
                }
            }
        }
        .padding(12)
        .containerBackground(Color(red: 29 / 255, green: 29 / 255, blue: 29 / 255), for: .widget)
    }

    private func label(title: String, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.headline)
            Text(title)
                .font(.caption2.bold())
        }
        .frame(maxWidth: .infinity, minHeight: 42)
        .foregroundStyle(.white)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }

    static func deepLink(source: String) -> URL { WidgetLink.feed(source) }
}

struct EksilikQuickAccessWidget: Widget {
    let kind = "EksilikQuickAccessWidget"

    static let families: [WidgetFamily] = [.systemSmall, .systemMedium]

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuickAccessProvider()) { _ in
            QuickAccessView()
        }
        .configurationDisplayName("ek$ilik kısayollar")
        .description("gündem, takip, debe ve bugüne hızlı erişim.")
        .supportedFamilies(Self.families)
    }
}
