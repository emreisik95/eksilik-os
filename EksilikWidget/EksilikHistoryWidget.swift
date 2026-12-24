import SwiftUI
import WidgetKit

/// This day in another year, with the year on a stepper.
struct HistoryContent {
    static let firstYear = 1999

    let year: Int
    let currentYear: Int
    let items: [WidgetFeedItem]
    let slot: String

    var lastYear: Int { currentYear - 1 }
    /// The year the dice lands on next; never the one on screen.
    var randomYear: Int {
        let count = lastYear - Self.firstYear + 1
        guard count > 1 else { return year }
        return Self.firstYear + (year - Self.firstYear + Int.random(in: 1..<count)) % count
    }

    static let sample = HistoryContent(
        year: 2010, currentYear: Calendar.current.component(.year, from: Date()),
        items: WidgetSample.topics, slot: ""
    )

    static func load(_ services: WidgetServices, _ family: WidgetFamily) async -> HistoryContent {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        let today = calendar.dateComponents([.year, .month, .day], from: services.now())
        let currentYear = today.year ?? 2026
        let years = firstYear..<max(firstYear + 1, currentYear)
        let slot = WidgetServices.slot("history", family)
        // Without a choice the widget visits another year every day.
        let day = calendar.ordinality(of: .day, in: .era, for: services.now()) ?? 0
        let year = services.choices.value(slot).flatMap { years.contains($0) ? $0 : nil }
            ?? firstYear + (day * 7) % years.count
        let items = await services.topics(
            path: "/basliklar/tarihte-bugun?year=\(year)",
            key: "history.\(year).\(today.month ?? 0)-\(today.day ?? 0)",
            freshness: 24 * 60 * 60
        )
        return HistoryContent(year: year, currentYear: currentYear, items: items, slot: slot)
    }
}

struct HistoryWidgetView: View {
    let entry: WidgetContentEntry<HistoryContent>
    @Environment(\.widgetFamily) private var family

    private var theme: WidgetTheme { entry.theme }
    private var content: HistoryContent { entry.content }

    var body: some View { layout(for: family) }

    func layout(for family: WidgetFamily) -> some View {
        Group {
            if family == .systemLarge {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center) {
                        yearLabel
                        Spacer()
                        controls
                    }
                    rows(9)
                }
            } else {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        yearLabel
                        Spacer(minLength: 0)
                        controls
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    rows(4)
                }
            }
        }
        .widgetSurface(theme)
    }

    private var yearLabel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("tarihte bugün")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(theme.mutedColor)
            Text(String(content.year))
                .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(theme.accentColor)
                .contentTransition(.numericText(value: Double(content.year)))
                .widgetAccentable()
            Text("\(content.currentYear - content.year) yıl önce")
                .font(.caption2)
                .foregroundStyle(theme.mutedColor)
        }
        .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        HStack(spacing: 6) {
            WidgetButton(
                symbol: "chevron.left", label: "önceki yıl", theme: theme,
                isEnabled: content.year > HistoryContent.firstYear,
                action: ShowInWidgetIntent(slot: content.slot, value: content.year - 1)
            )
            WidgetButton(
                symbol: "dice", label: "rastgele yıl", theme: theme,
                action: ShowInWidgetIntent(slot: content.slot, value: content.randomYear)
            )
            WidgetButton(
                symbol: "chevron.right", label: "sonraki yıl", theme: theme,
                isEnabled: content.year < content.lastYear,
                action: ShowInWidgetIntent(slot: content.slot, value: content.year + 1)
            )
        }
    }

    @ViewBuilder
    private func rows(_ count: Int) -> some View {
        if content.items.isEmpty {
            WidgetMessage(text: "o yılın bugününden başlık bulunamadı", theme: theme)
        } else {
            WidgetTopicRows(
                items: Array(content.items.prefix(count)), rowCount: count,
                fallback: "gundem", theme: theme
            )
        }
    }
}

struct EksilikHistoryWidget: Widget {
    let kind = "EksilikHistoryWidget"
    static let families: [WidgetFamily] = [.systemMedium, .systemLarge]

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind, intent: EksilikThemeIntent.self,
            provider: WidgetContentProvider(sample: HistoryContent.sample, content: HistoryContent.load)
        ) { HistoryWidgetView(entry: $0) }
            .configurationDisplayName("tarihte bugün")
            .description("yılı değiştir, sözlükte o yıl bugün ne konuşulduğuna bak.")
            .supportedFamilies(Self.families)
            .contentMarginsDisabled()
    }
}
