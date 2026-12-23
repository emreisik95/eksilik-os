import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Links

enum WidgetLink {
    static func feed(_ source: String) -> URL {
        url(host: "feed", query: URLQueryItem(name: "source", value: source))
    }

    static func item(_ item: WidgetFeedItem, fallback: String) -> URL {
        if item.link.isEmpty { return feed(fallback) }
        if item.link.hasPrefix("/entry/"), let id = item.link.split(separator: "/").last {
            return url(host: "entry", path: "/\(id)")
        }
        return url(host: "topic", query: URLQueryItem(name: "link", value: item.link))
    }

    static func offline(id: String? = nil) -> URL {
        url(host: "offline", path: id.map { "/\($0)" } ?? "")
    }

    private static func url(host: String, path: String = "", query: URLQueryItem? = nil) -> URL {
        var components = URLComponents()
        components.scheme = "eksilik"
        components.host = host
        components.path = path
        components.queryItems = query.map { [$0] }
        return components.url ?? URL(fileURLWithPath: "/")
    }
}

// MARK: - Shared pieces

extension WidgetTheme {
    var mutedColor: Color { textColor.opacity(0.62) }
    var lineColor: Color { textColor.opacity(0.13) }
    var buttonColor: Color { textColor.opacity(0.09) }
}

extension View {
    func widgetSurface(_ theme: WidgetTheme) -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(theme.bgColor, for: .widget)
    }
}

/// A capsule label. Tinted and clear home screens draw every color as one, which
/// would hide dark text on an accent fill, so those get a translucent fill instead.
struct WidgetCapsule: ViewModifier {
    let theme: WidgetTheme
    var isFilled = true
    @Environment(\.widgetRenderingMode) private var renderingMode

    func body(content: Content) -> some View {
        let isFullColor = renderingMode == .fullColor
        content
            .foregroundStyle(isFilled && isFullColor ? theme.bgColor : theme.textColor)
            .background(fill(isFullColor: isFullColor), in: Capsule())
            .contentShape(Capsule())
    }

    private func fill(isFullColor: Bool) -> Color {
        guard isFilled else { return theme.buttonColor }
        return isFullColor ? theme.accentColor : theme.textColor.opacity(0.3)
    }
}

struct WidgetHeader<Controls: View>: View {
    let title: String
    let theme: WidgetTheme
    var detail: String?
    @ViewBuilder let controls: Controls

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.footnote.bold())
                .foregroundStyle(theme.accentColor)
                .widgetAccentable()
            if let detail {
                Text(detail)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(theme.mutedColor)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 4)
            controls
        }
        .lineLimit(1)
        .frame(height: 28)
    }
}

struct WidgetButton<Action: AppIntent>: View {
    let symbol: String
    let label: String
    let theme: WidgetTheme
    var isEnabled = true
    let action: Action

    var body: some View {
        Button(intent: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(theme.textColor)
                .frame(width: 34, height: 28)
                .background(theme.buttonColor, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

/// Steps through a list that is longer than the widget.
struct WidgetPager: View {
    let slot: String
    let offset: Int
    let step: Int
    let count: Int
    let theme: WidgetTheme

    var previous: Int { max(0, offset - step) }
    var next: Int { offset + step }

    static func range(offset: Int, step: Int, count: Int) -> String {
        let last = min(count, offset + step)
        return last <= offset + 1 ? "\(offset + 1)/\(count)" : "\(offset + 1)–\(last)/\(count)"
    }

    var body: some View {
        HStack(spacing: 6) {
            WidgetButton(
                symbol: "chevron.left", label: "önceki", theme: theme, isEnabled: offset > 0,
                action: ShowInWidgetIntent(slot: slot, value: previous)
            )
            WidgetButton(
                symbol: "chevron.right", label: "sonraki", theme: theme, isEnabled: next < count,
                action: ShowInWidgetIntent(slot: slot, value: next)
            )
        }
    }
}

struct WidgetTopicRows: View {
    let items: [WidgetFeedItem]
    /// Rows keep their height on a short last page.
    let rowCount: Int
    let fallback: String
    let theme: WidgetTheme

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<rowCount, id: \.self) { index in
                if index < items.count {
                    row(items[index])
                        .overlay(alignment: .top) {
                            if index > 0 { theme.lineColor.frame(height: 1) }
                        }
                } else {
                    Color.clear.frame(maxHeight: .infinity)
                }
            }
        }
        .invalidatableContent()
    }

    private func row(_ item: WidgetFeedItem) -> some View {
        Link(destination: WidgetLink.item(item, fallback: fallback)) {
            HStack(spacing: 8) {
                Text(item.title)
                    .font(.footnote)
                    .foregroundStyle(theme.textColor)
                Spacer(minLength: 0)
                if let metadata = item.metadata, !metadata.isEmpty {
                    Text(metadata)
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(theme.accentColor)
                        .widgetAccentable()
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
    }
}

struct WidgetMessage: View {
    let text: String
    let theme: WidgetTheme

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(theme.mutedColor)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Provider shared by the widgets that only have a look to configure

struct EksilikThemeIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Görünüm"
    static var description: IntentDescription = "Widget'ın renklerini seçer."

    @Parameter(title: "Tema", default: .app)
    var theme: WidgetTheme
}

struct WidgetContentEntry<Content>: TimelineEntry {
    let date: Date
    let theme: WidgetTheme
    let content: Content
}

struct WidgetContentProvider<Content>: AppIntentTimelineProvider {
    var services = WidgetServices()
    /// What the widget gallery shows; it never touches the network.
    let sample: Content
    let content: (WidgetServices, WidgetFamily) async -> Content

    func placeholder(in context: Context) -> WidgetContentEntry<Content> {
        WidgetContentEntry(date: services.now(), theme: .app, content: sample)
    }

    func snapshot(for intent: EksilikThemeIntent, in context: Context) async -> WidgetContentEntry<Content> {
        if context.isPreview { return placeholder(in: context) }
        return await entry(theme: intent.theme, family: context.family)
    }

    func timeline(for intent: EksilikThemeIntent, in context: Context) async -> Timeline<WidgetContentEntry<Content>> {
        await timeline(theme: intent.theme, family: context.family)
    }

    func timeline(theme: WidgetTheme, family: WidgetFamily) async -> Timeline<WidgetContentEntry<Content>> {
        let entry = await entry(theme: theme, family: family)
        return Timeline(
            entries: [entry],
            policy: .after(entry.date.addingTimeInterval(WidgetServices.refreshInterval))
        )
    }

    private func entry(theme: WidgetTheme, family: WidgetFamily) async -> WidgetContentEntry<Content> {
        let content = await content(services, family)
        return WidgetContentEntry(date: services.now(), theme: theme, content: content)
    }
}

enum WidgetSample {
    static let topics = [
        ("sabah kahvesi", "128"), ("kitap önerileri", "96"), ("istanbul'da sonbahar", "84"),
        ("evden çalışmak", "71"), ("yağmurlu günde ne dinlenir", "63"), ("tren yolculuğu", "52"),
        ("en iyi menemen tarifi", "47"), ("yeni başlayanlar için satranç", "38"),
        ("sahaf gezmek", "31"), ("gece yürüyüşü", "24"),
    ].enumerated().map { index, topic in
        WidgetFeedItem(title: topic.0, subtitle: nil, metadata: topic.1, link: "/ornek--\(index + 1)")
    }
}
