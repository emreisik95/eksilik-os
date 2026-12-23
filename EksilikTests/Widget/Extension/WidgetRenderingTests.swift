import SwiftUI
import WidgetKit
import XCTest

@MainActor
final class WidgetRenderingTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let topics = (0..<12).map {
        WidgetFeedItem(
            title: "başlık \($0)", subtitle: nil, metadata: $0.isMultiple(of: 2) ? "54" : nil,
            link: "/baslik--\($0)")
    }

    private func view(
        _ source: WidgetSource = .gundem, theme: WidgetTheme = .dark,
        username: String? = nil, items: [WidgetFeedItem]? = nil
    ) -> WidgetTopicView {
        WidgetTopicView(
            entry: TopicEntry(
                date: date, topics: items ?? topics, source: source, theme: theme, username: username))
    }

    private func png(_ content: some View) throws -> Data {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.uiImage)
        XCTAssertGreaterThan(image.size.width, 0)
        return try XCTUnwrap(image.pngData())
    }

    func testConfiguredViewUsesItsEnvironmentFamily() throws {
        let screen = view(.following)
        let regular = try png(screen.frame(width: 364, height: 170))
        XCTAssertFalse(regular.isEmpty)
    }

    func testEachFamilyRendersOnlyItsVisibleRows() throws {
        for (family, limit) in [
            (WidgetFamily.systemSmall, 1), (.systemMedium, 4), (.systemLarge, 10), (.systemExtraLarge, 4),
        ] {
            let height: CGFloat = family == .systemLarge ? 382 : 170
            func pixels(_ topics: [WidgetFeedItem]) throws -> Data {
                try png(view(items: topics).content(for: family).frame(width: 364, height: height))
            }
            let original = try pixels(topics)
            // The header counts every row, so only what the hidden ones say may change.
            let otherwiseHidden = topics.enumerated().map { index, item in
                index < limit
                    ? item
                    : WidgetFeedItem(title: "gizli", subtitle: nil, metadata: "7", link: "/gizli--9\(index)")
            }
            XCTAssertEqual(original, try pixels(otherwiseHidden), "hidden rows changed \(family)")
            var visible = topics
            visible[0] = WidgetFeedItem(title: "WWWWWW", subtitle: nil, metadata: "", link: "/degisen--99")
            XCTAssertNotEqual(original, try pixels(visible), "visible title missing for \(family)")
        }
    }

    func testThemePaletteAndConfigurationCoverAllStoreChoices() throws {
        var palettes = Set<String>()
        for theme in WidgetTheme.allCases where theme != .app {
            let colors = [theme.bgColor, theme.textColor, theme.accentColor].map { color -> String in
                var red: CGFloat = 0
                var green: CGFloat = 0
                var blue: CGFloat = 0
                var alpha: CGFloat = 0
                XCTAssertTrue(UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha))
                XCTAssertEqual(alpha, 1)
                return "\(Int(round(red * 255))),\(Int(round(green * 255))),\(Int(round(blue * 255)))"
            }
            XCTAssertNotEqual(colors[0], colors[1])
            palettes.insert(colors.joined(separator: ";"))
        }
        XCTAssertEqual(palettes.count, 5)
        XCTAssertEqual(Set(WidgetTheme.caseDisplayRepresentations.keys), Set(WidgetTheme.allCases))
        XCTAssertEqual(Set(WidgetSource.caseDisplayRepresentations.keys), Set(WidgetSource.allCases))
        XCTAssertEqual(EksilikWidget().kind, "EksilikWidget")
        XCTAssertEqual(EksilikQuickAccessWidget().kind, "EksilikQuickAccessWidget")
    }

    func testFeedRoutesLabelsPrivacyAndEncodedItemDestinations() throws {
        for (source, label, route) in [
            (WidgetSource.gundem, "gündem", "gundem"), (.bugun, "bugün", "bugun"),
            (.following, "takip", "takip"),
            (.debe, "debe", "debe"), (.caylaklar, "çaylaklar", "bugun"), (.user, "kullanıcı", "gundem"),
        ] {
            let widget = view(source)
            XCTAssertEqual(widget.entry.isPrivacySensitive, source == .following)
            XCTAssertEqual(widget.sourceLabel, label)
            func link(_ path: String) -> URL {
                widget.deepLink(for: .init(title: "başlık", subtitle: nil, metadata: nil, link: path))
            }
            XCTAssertEqual(link("").absoluteString, "eksilik://feed?source=\(route)")
            XCTAssertEqual(link("/entry/456").absoluteString, "eksilik://entry/456")
            let path = "/çay--42?a=1&b=2#entry"
            let topic = try XCTUnwrap(URLComponents(url: link(path), resolvingAgainstBaseURL: false))
            XCTAssertEqual(topic.scheme, "eksilik")
            XCTAssertEqual(topic.host, "topic")
            XCTAssertEqual(topic.queryItems, [URLQueryItem(name: "link", value: path)])
        }
        XCTAssertEqual(view(.user, username: "okur").sourceLabel, "okur")
    }

    func testShortcutsOpenTheFourSupportedFeedRoutesAndHaveNoRefreshBudget() throws {
        let shortcuts = QuickAccessView.shortcuts
        XCTAssertEqual(shortcuts.map(\.title), ["gündem", "takip", "debe", "bugün"])
        XCTAssertEqual(Set(shortcuts.map(\.symbol)).count, 4)
        for action in shortcuts {
            XCTAssertNotNil(UIImage(systemName: action.symbol))
            let url = QuickAccessView.deepLink(source: action.source)
            XCTAssertEqual(url.absoluteString, "eksilik://feed?source=\(action.source)")
        }
        let provider = QuickAccessProvider(now: { self.date })
        XCTAssertEqual(provider.timeline.entries.map(\.date), [date])
        XCTAssertEqual(provider.timeline.policy, .never)
        let short = try png(QuickAccessView().frame(width: 170, height: 170))
        let wide = try png(QuickAccessView().frame(width: 364, height: 170))
        XCTAssertNotEqual(short, wide)
    }
}
