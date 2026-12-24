import SwiftUI
import WidgetKit

/// Entry counts of the popular topics at two moments.
struct PulseReadings: Codable, Equatable {
    var counts: [String: Int]
    var takenAt: Date
    var previousCounts: [String: Int]?
    var previousAt: Date?

    /// Readings closer than this are the same moment; growth would read as zero.
    static let minimumGap: TimeInterval = 10 * 60

    func adding(_ counts: [String: Int], at date: Date) -> PulseReadings {
        guard date > takenAt else { return self }
        guard date.timeIntervalSince(takenAt) >= Self.minimumGap || previousCounts == nil else {
            return PulseReadings(
                counts: counts, takenAt: date, previousCounts: previousCounts, previousAt: previousAt
            )
        }
        return PulseReadings(counts: counts, takenAt: date, previousCounts: self.counts, previousAt: takenAt)
    }
}

struct PulseContent {
    struct Row: Identifiable, Equatable {
        let item: WidgetFeedItem
        let count: Int
        let growth: Int?
        var id: String { item.id }
    }

    let rows: [Row]
    let minutes: Int?
    let updatedAt: Date?
    let slot: String

    static let sample = PulseContent(
        rows: WidgetSample.topics.enumerated().map { index, topic in
            Row(item: topic, count: WidgetFeedParser.count(topic.metadata) ?? 0, growth: max(1, 34 - index * 4))
        },
        minutes: 30, updatedAt: Date(), slot: ""
    )

    static func load(_ services: WidgetServices, _ family: WidgetFamily) async -> PulseContent {
        let slot = WidgetServices.slot("pulse", family)
        guard let feed = await services.feed(
            .popular, refreshing: services.choices.takeRefreshRequest(slot)
        ) else { return PulseContent(rows: [], minutes: nil, updatedAt: nil, slot: slot) }

        let counts = Dictionary(
            feed.items.compactMap { item in WidgetFeedParser.count(item.metadata).map { (item.id, $0) } },
            uniquingKeysWith: max
        )
        let saved = services.cache.load(PulseReadings.self, for: "pulse")?.value
        let readings = saved?.adding(counts, at: feed.updatedAt)
            ?? PulseReadings(counts: counts, takenAt: feed.updatedAt)
        if readings != saved { services.cache.save(readings, for: "pulse", at: services.now()) }

        return PulseContent(
            rows: rows(items: feed.items, readings: readings),
            minutes: readings.previousAt.map { max(1, Int(readings.takenAt.timeIntervalSince($0) / 60)) },
            updatedAt: feed.updatedAt, slot: slot
        )
    }

    static func rows(items: [WidgetFeedItem], readings: PulseReadings) -> [Row] {
        items.compactMap { item -> Row? in
            guard let count = readings.counts[item.id] else { return nil }
            // A topic that was not listed before has no known growth.
            let growth = readings.previousCounts?[item.id].map { max(0, count - $0) }
            return Row(item: item, count: count, growth: growth)
        }
        .sorted { ($0.growth ?? -1, $0.count) > ($1.growth ?? -1, $1.count) }
    }
}

struct PulseWidgetView: View {
    let entry: WidgetContentEntry<PulseContent>
    @Environment(\.widgetFamily) private var family

    private var theme: WidgetTheme { entry.theme }
    private var content: PulseContent { entry.content }

    var body: some View { layout(for: family) }

    func layout(for family: WidgetFamily) -> some View {
        let limit = family == .systemLarge ? 9 : 4
        let rows = Array(content.rows.prefix(limit))
        let largest = max(1, rows.map(\.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(
                title: "gündem nabzı", theme: theme,
                detail: content.minutes.map { "son \($0) dk" }
            ) {
                if let updatedAt = content.updatedAt {
                    Text(updatedAt, style: .time)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(theme.mutedColor)
                }
                WidgetButton(
                    symbol: "arrow.clockwise", label: "yenile", theme: theme,
                    action: RefreshWidgetIntent(slot: content.slot)
                )
            }
            if rows.isEmpty {
                WidgetMessage(text: "akış şu an yüklenemedi", theme: theme)
            } else {
                VStack(spacing: 4) {
                    ForEach(0..<limit, id: \.self) { index in
                        if index < rows.count { row(rows[index], largest: largest) } else { Color.clear }
                    }
                }
                .invalidatableContent()
            }
        }
        .widgetSurface(theme)
    }

    private func row(_ row: PulseContent.Row, largest: Int) -> some View {
        Link(destination: WidgetLink.item(row.item, fallback: "gundem")) {
            HStack(spacing: 8) {
                Text(row.item.title)
                    .font(.footnote)
                    .foregroundStyle(theme.textColor)
                Spacer(minLength: 0)
                if let growth = row.growth, growth > 0 {
                    Text("+\(growth)")
                        .font(.caption2.monospacedDigit().bold())
                        .foregroundStyle(theme.accentColor)
                        .widgetAccentable()
                }
                Text("\(row.count)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(theme.mutedColor)
                    .contentTransition(.numericText(value: Double(row.count)))
            }
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .leading) {
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 6)
                        .fill(theme.accentColor.opacity(0.22))
                        .frame(width: max(12, proxy.size.width * CGFloat(row.count) / CGFloat(largest)))
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
    }
}

struct EksilikPulseWidget: Widget {
    let kind = "EksilikPulseWidget"
    static let families: [WidgetFamily] = [.systemMedium, .systemLarge]

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind, intent: EksilikThemeIntent.self,
            provider: WidgetContentProvider(sample: PulseContent.sample, content: PulseContent.load)
        ) { PulseWidgetView(entry: $0) }
            .configurationDisplayName("gündem nabzı")
            .description("hangi başlık hızlanıyor? son bakıştan beri gelen entry sayısı.")
            .supportedFamilies(Self.families)
            .contentMarginsDisabled()
    }
}
