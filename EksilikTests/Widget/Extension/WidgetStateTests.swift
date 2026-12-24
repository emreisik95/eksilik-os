import SwiftUI
import WidgetKit
import XCTest

/// What the widgets take from the app group, and what they show when there is nothing to take.
@MainActor
final class WidgetStateTests: XCTestCase {
    /// iOS finds a placed widget by its kind; another name removes it from people's Home Screens.
    func testEveryWidgetKeepsTheKindPeopleHaveAlreadyPlaced() {
        XCTAssertEqual(kindAndConfiguration(EksilikWidget()), "EksilikWidget")
        XCTAssertEqual(kindAndConfiguration(EksilikQuickAccessWidget()), "EksilikQuickAccessWidget")
        XCTAssertEqual(kindAndConfiguration(EksilikTabsWidget()), "EksilikTabsWidget")
        XCTAssertEqual(kindAndConfiguration(EksilikDebeWidget()), "EksilikDebeWidget")
        XCTAssertEqual(kindAndConfiguration(EksilikHistoryWidget()), "EksilikHistoryWidget")
        XCTAssertEqual(kindAndConfiguration(EksilikRandomWidget()), "EksilikRandomWidget")
        XCTAssertEqual(kindAndConfiguration(EksilikReadingListWidget()), "EksilikReadingListWidget")
        XCTAssertEqual(kindAndConfiguration(EksilikPulseWidget()), "EksilikPulseWidget")
        XCTAssertEqual(kindAndConfiguration(EksilikLockWidget()), "EksilikLockWidget")
    }

    /// The kind as the finished configuration carries it, not as the type declares it.
    private func kindAndConfiguration(_ widget: some Widget) -> String? {
        func find(_ value: Any, depth: Int) -> String? {
            guard depth < 12 else { return nil }
            for child in Mirror(reflecting: value).children {
                if child.label == "kind", let kind = child.value as? String { return kind }
                if let kind = find(child.value, depth: depth + 1) { return kind }
            }
            return nil
        }
        return find(widget.body, depth: 0)
    }

    func testTheAppThemeFollowsTheColorsTheAppHandedOver() throws {
        let defaults = try appGroupDefaults(restoring: "widget.palette")
        defaults.removeObject(forKey: "widget.palette")
        for color in [\WidgetTheme.bgColor, \.textColor, \.accentColor] {
            XCTAssertEqual(try pixel(WidgetTheme.app[keyPath: color]), try pixel(WidgetTheme.dark[keyPath: color]))
        }

        WidgetSharedState.shared.save(WidgetPalette(background: 0x102030, text: 0xF0E0D0, accent: 0xFF8000))
        XCTAssertEqual(try pixel(WidgetTheme.app.bgColor), [0x10, 0x20, 0x30])
        XCTAssertEqual(try pixel(WidgetTheme.app.textColor), [0xF0, 0xE0, 0xD0])
        XCTAssertEqual(try pixel(WidgetTheme.app.accentColor), [0xFF, 0x80, 0x00])
    }

    func testReadingListPagesThroughSavedTopicsAndCountsTheFinishedOnes() async throws {
        let fixture = try WidgetFixture()
        defer { fixture.remove() }
        let services = fixture.services
        let empty = await ReadingListContent.load(services, .systemMedium)
        XCTAssertTrue(empty.items.isEmpty)
        XCTAssertEqual(empty.offset, 0)

        services.shared.replaceReadingList(with: (1...5).map {
            WidgetReadingItem(id: "a\($0)", title: "başlık \($0)", pageCount: $0)
        })
        services.shared.setRead(true, id: "a4")
        services.choices.set(3, for: empty.slot)
        let medium = await ReadingListContent.load(services, .systemMedium)
        XCTAssertEqual(medium.items.map(\.id), ["a1", "a2", "a3", "a4", "a5"])
        XCTAssertEqual(medium.readCount, 1)
        XCTAssertEqual(medium.offset, 3)
        // Another size keeps a page of its own.
        let large = await ReadingListContent.load(services, .systemLarge)
        XCTAssertEqual(large.offset, 0)
        XCTAssertNotEqual(large.slot, medium.slot)
    }

    func testTheCheckMarkOnTheWidgetIsSavedForTheApp() async throws {
        _ = try appGroupDefaults(restoring: "widget.readingList")
        let shared = WidgetSharedState.shared
        shared.replaceReadingList(with: [
            WidgetReadingItem(id: "b1", title: "biten", pageCount: 2),
            WidgetReadingItem(id: "b2", title: "bekleyen", pageCount: 1),
        ])
        _ = try await MarkReadingItemIntent(itemID: "b1", isRead: true).perform()
        XCTAssertEqual(shared.readingList.map(\.isRead), [true, false])
        _ = try await MarkReadingItemIntent(itemID: "b1", isRead: false).perform()
        XCTAssertEqual(shared.readingList.map(\.isRead), [false, false])
    }

    /// iOS creates the intent empty and then fills in the saved values.
    func testButtonsWorkWhenTheirValuesAreFilledInAfterwards() async throws {
        let slot = "test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: WidgetSnapshotStore.appGroupID))
        addTeardownBlock {
            defaults.removeObject(forKey: "widget.choice.\(slot)")
            defaults.removeObject(forKey: "widget.refresh.\(slot)")
        }
        var show = ShowInWidgetIntent()
        show.slot = slot
        show.value = 4
        _ = try await show.perform()
        XCTAssertEqual(WidgetChoices.shared.value(slot), 4)

        var refresh = RefreshWidgetIntent()
        refresh.slot = slot
        _ = try await refresh.perform()
        XCTAssertNil(WidgetChoices.shared.value(slot))
        XCTAssertTrue(WidgetChoices.shared.takeRefreshRequest(slot))
        XCTAssertFalse(WidgetChoices.shared.takeRefreshRequest(slot))

        _ = try appGroupDefaults(restoring: "widget.readingList")
        WidgetSharedState.shared.replaceReadingList(
            with: [WidgetReadingItem(id: slot, title: "başlık", pageCount: 1)]
        )
        var mark = MarkReadingItemIntent()
        mark.itemID = slot
        mark.isRead = true
        _ = try await mark.perform()
        XCTAssertEqual(WidgetSharedState.shared.readingList.map(\.isRead), [true])

        let originalOpen = OpenFeedIntent.open
        defer { OpenFeedIntent.open = originalOpen }
        var opened: [URL] = []
        OpenFeedIntent.open = { opened.append($0) }
        var feed = OpenFeedIntent()
        feed.source = "debe"
        _ = try await feed.perform()
        XCTAssertEqual(opened.map(\.absoluteString), ["eksilik://feed?source=debe"])
    }

    func testWidgetsWithoutTopicsSayWhyInsteadOfDrawingAnEmptyCard() throws {
        let debe = DebeWidgetView(
            entry: entry(DebeContent(items: [], index: 0, text: nil, slot: ""))
        ).layout(for: .systemMedium)
        let history = HistoryWidgetView(
            entry: entry(HistoryContent(year: 2003, currentYear: 2026, items: [], slot: ""))
        ).layout(for: .systemMedium)
        let random = RandomWidgetView(
            entry: entry(RandomContent(items: [], index: 0, slot: ""))
        ).layout(for: .systemMedium)
        let pulse = PulseWidgetView(
            entry: entry(PulseContent(rows: [], minutes: nil, updatedAt: nil, slot: ""))
        ).layout(for: .systemMedium)
        let size = CGSize(width: 364, height: 170)
        let blank = try inkedPixels(Color.clear, size)
        XCTAssertEqual(blank, 0)
        for (name, ink) in [
            ("debe", try inkedPixels(debe, size)), ("tarih", try inkedPixels(history, size)),
            ("rastgele", try inkedPixels(random, size)), ("nabız", try inkedPixels(pulse, size)),
        ] {
            XCTAssertGreaterThan(ink, 200, name)
        }

        let lock = LockWidgetView(entry: entry(LockContent(items: [], index: 0, slot: "")))
        for (family, size) in [
            (WidgetFamily.accessoryRectangular, CGSize(width: 172, height: 76)),
            (.accessoryCircular, CGSize(width: 76, height: 76)),
        ] {
            XCTAssertGreaterThan(try inkedPixels(lock.layout(for: family), size), 100, "\(family)")
        }
    }

    /// The system draws `body`, which picks the layout by the size the widget was placed in.
    func testEveryWidgetDrawsTheLayoutOfItsOwnSize() throws {
        let size = CGSize(width: 364, height: 382)
        let views: [(String, AnyView)] = [
            ("sekme", AnyView(TabsWidgetView(entry: entry(.sample)))),
            ("debe", AnyView(DebeWidgetView(entry: entry(.sample)))),
            ("tarih", AnyView(HistoryWidgetView(entry: entry(.sample)))),
            ("rastgele", AnyView(RandomWidgetView(entry: entry(.sample)))),
            ("okuma", AnyView(ReadingListWidgetView(entry: entry(.sample)))),
            ("nabız", AnyView(PulseWidgetView(entry: entry(.sample)))),
            ("kilit", AnyView(LockWidgetView(entry: entry(.sample)))),
            ("kısayol", AnyView(QuickAccessView())),
        ]
        for (name, view) in views {
            XCTAssertGreaterThan(try inkedPixels(view, size), 200, name)
        }
    }

    func testAnEmptyFeedShowsItsExplanationAndOffersToTryAgain() throws {
        let explanation = WidgetFeedItem(title: "başlık yok", subtitle: nil, metadata: nil, link: "")
        func view(_ source: WidgetSource) -> WidgetTopicView {
            WidgetTopicView(entry: TopicEntry(
                date: Date(timeIntervalSince1970: 1_800_000_000), topics: [explanation], source: source,
                theme: .light, username: nil
            ))
        }
        XCTAssertEqual(view(.gundem).entry.message, "başlık yok")

        // The followed topics come from the app, so the widget cannot fetch them again.
        let small = CGSize(width: 170, height: 170)
        let bottom = CGRect(x: 0, y: 125, width: 170, height: 45)
        XCTAssertGreaterThan(try inkedPixels(view(.gundem).content(for: .systemSmall), small, in: bottom), 20)
        XCTAssertEqual(try inkedPixels(view(.following).content(for: .systemSmall), small, in: bottom), 0)

        let medium = CGSize(width: 364, height: 170)
        let headerEnd = CGRect(x: 264, y: 0, width: 100, height: 45)
        XCTAssertGreaterThan(try inkedPixels(view(.gundem).content(for: .systemMedium), medium, in: headerEnd), 20)
        XCTAssertEqual(try inkedPixels(view(.following).content(for: .systemMedium), medium, in: headerEnd), 0)
        let middle = CGRect(x: 100, y: 60, width: 164, height: 80)
        XCTAssertGreaterThan(try inkedPixels(view(.following).content(for: .systemMedium), medium, in: middle), 100)
    }

    func testRowsKeepTheirHeightOnAShortLastPage() throws {
        let item = WidgetFeedItem(title: "son başlık", subtitle: nil, metadata: "12", link: "/son--1")
        let size = CGSize(width: 300, height: 160)
        let rows = WidgetTopicRows(items: [item], rowCount: 4, fallback: "gundem", theme: .light)
        let firstRow = CGRect(x: 0, y: 0, width: 300, height: 40)
        let ink = try inkedPixels(rows, size)
        XCTAssertGreaterThan(ink, 100)
        XCTAssertEqual(try inkedPixels(rows, size, in: firstRow), ink)
    }

    func testTheSmallShortcutWidgetDrawsAllFourShortcuts() throws {
        let size = CGSize(width: 170, height: 170)
        let view = QuickAccessView().layout(for: .systemSmall)
        for left in [CGFloat(12), 89] {
            for top in [CGFloat(40), 100] {
                let area = CGRect(x: left, y: top, width: 69, height: 45)
                XCTAssertGreaterThan(try inkedPixels(view, size, in: area), 50, "\(area)")
            }
        }
    }

    // MARK: - Helpers

    private func entry<Content>(_ content: Content) -> WidgetContentEntry<Content> {
        WidgetContentEntry(date: Date(timeIntervalSince1970: 1_800_000_000), theme: .light, content: content)
    }

    /// The app group is shared with the installed app, so its own value comes back afterwards.
    private func appGroupDefaults(restoring key: String) throws -> UserDefaults {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: WidgetSnapshotStore.appGroupID))
        let original = defaults.data(forKey: key)
        addTeardownBlock { defaults.set(original, forKey: key) }
        return defaults
    }

    private func pixel(_ color: Color) throws -> [UInt8] {
        Array(try bitmap(color, CGSize(width: 1, height: 1)).prefix(3))
    }

    /// Pixels that differ from the corner, which every layout leaves to the background.
    private func inkedPixels(_ view: some View, _ size: CGSize, in area: CGRect? = nil) throws -> Int {
        let bytes = try bitmap(view, size)
        let corner = Array(bytes.prefix(4))
        return stride(from: 0, to: bytes.count, by: 4).filter { start in
            if let area {
                let (row, column) = (start / 4).quotientAndRemainder(dividingBy: Int(size.width))
                guard area.contains(CGPoint(x: column, y: row)) else { return false }
            }
            return (0..<4).contains { abs(Int(bytes[start + $0]) - Int(corner[$0])) > 40 }
        }.count
    }

    private func bitmap(_ view: some View, _ size: CGSize) throws -> [UInt8] {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        let width = Int(size.width), height = Int(size.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }
}
