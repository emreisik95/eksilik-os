import SwiftUI
import WidgetKit
import XCTest

/// Draws every widget once per size and keeps the pictures for review.
@MainActor
final class WidgetDrawingTests: XCTestCase {
    private let sizes: [WidgetFamily: CGSize] = [
        .systemSmall: CGSize(width: 170, height: 170), .systemMedium: CGSize(width: 364, height: 170),
        .systemLarge: CGSize(width: 364, height: 382), .accessoryRectangular: CGSize(width: 172, height: 76),
        .accessoryCircular: CGSize(width: 76, height: 76), .accessoryInline: CGSize(width: 260, height: 26),
    ]

    private func draw(_ name: String, _ family: WidgetFamily, _ theme: WidgetTheme, _ view: some View) throws {
        let size = try XCTUnwrap(sizes[family])
        let renderer = ImageRenderer(
            content: view.frame(width: size.width, height: size.height)
                .background(theme.bgColor)
                .clipShape(RoundedRectangle(cornerRadius: size.height > 100 ? 24 : 6))
        )
        renderer.scale = 3
        let image = try XCTUnwrap(renderer.uiImage, name)
        XCTAssertEqual(image.size, size, name)
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func entry<Content>(_ content: Content, _ theme: WidgetTheme) -> WidgetContentEntry<Content> {
        WidgetContentEntry(date: Date(timeIntervalSince1970: 1_800_000_000), theme: theme, content: content)
    }

    func testHomeScreenWidgetsDrawTheirSamples() throws {
        for (family, size) in [(WidgetFamily.systemMedium, "orta"), (.systemLarge, "büyük")] {
            let tabs = TabsWidgetView(entry: entry(.sample, .dark))
            try draw("sekme-\(size)", family, .dark, tabs.layout(for: family))
            let debe = DebeWidgetView(entry: entry(.sample, .light))
            try draw("debe-\(size)", family, .light, debe.layout(for: family))
            let history = HistoryWidgetView(entry: entry(.sample, .classic))
            try draw("tarih-\(size)", family, .classic, history.layout(for: family))
            let reading = ReadingListWidgetView(entry: entry(.sample, .oled))
            try draw("okuma-\(size)", family, .oled, reading.layout(for: family))
            let pulse = PulseWidgetView(entry: entry(.sample, .twitter))
            try draw("nabız-\(size)", family, .twitter, pulse.layout(for: family))
            try draw("akış-\(size)", family, .dark, WidgetTopicView(entry: .placeholder).content(for: family))
        }
        for (family, size) in [(WidgetFamily.systemSmall, "küçük"), (.systemMedium, "orta")] {
            let random = RandomWidgetView(entry: entry(.sample, .light))
            try draw("rastgele-\(size)", family, .light, random.layout(for: family))
        }
        try draw("akış-küçük", .systemSmall, .dark, WidgetTopicView(entry: .placeholder).content(for: .systemSmall))
    }

    func testLockScreenWidgetDrawsItsSample() throws {
        for (family, size) in [
            (WidgetFamily.accessoryRectangular, "dikdörtgen"), (.accessoryCircular, "yuvarlak"),
            (.accessoryInline, "satır"),
        ] {
            let view = LockWidgetView(entry: entry(.sample, .dark)).layout(for: family)
            try draw("kilit-\(size)", family, .dark, view.foregroundStyle(.white))
        }
    }

    func testListsWithNothingInThemDrawAnExplanation() throws {
        let noTabs = TabsContent(tab: .following, items: [], offset: 0, tabSlot: "", listSlot: "")
        let tabs = TabsWidgetView(entry: entry(noTabs, .dark))
        try draw("boş-sekme", .systemMedium, .dark, tabs.layout(for: .systemMedium))
        let noList = ReadingListContent(items: [], offset: 0, slot: "")
        let reading = ReadingListWidgetView(entry: entry(noList, .dark))
        try draw("boş-okuma", .systemMedium, .dark, reading.layout(for: .systemMedium))
    }
}
