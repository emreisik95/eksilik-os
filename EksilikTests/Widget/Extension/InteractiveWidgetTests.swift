import SwiftUI
import WidgetKit
import XCTest

@MainActor
final class InteractiveWidgetTests: XCTestCase {
    private let clock = Date(timeIntervalSince1970: 1_800_000_000)
    private var fixture: WidgetFixture!

    override func setUpWithError() throws { fixture = try WidgetFixture(now: clock) }
    override func tearDown() { fixture.remove() }

    private func topics(_ count: Int, prefix: String = "başlık") -> String {
        WidgetFixture.topicPage((1...count).map { ("\(prefix) \($0)", "\($0)") })
    }

    // MARK: - Choices

    func testAChoiceStaysUntilItsLifetimeEndsAndARefreshStartsOver() {
        let choices = fixture.services.choices
        XCTAssertNil(choices.value("liste"))
        choices.set(4, for: "liste")
        XCTAssertEqual(choices.value("liste", lifetime: 60), 4)
        XCTAssertNil(choices.value("başka"))

        var later = choices
        later.now = { self.clock.addingTimeInterval(60) }
        XCTAssertNil(later.value("liste", lifetime: 60))
        XCTAssertEqual(later.value("liste"), 4)

        choices.requestRefresh("liste")
        XCTAssertNil(choices.value("liste"))
        XCTAssertTrue(choices.takeRefreshRequest("liste"))
        XCTAssertFalse(choices.takeRefreshRequest("liste"))
    }

    func testAnOffsetOutsideAShorterListFallsBackToTheTop() {
        let services = fixture.services
        services.choices.set(8, for: "liste")
        XCTAssertEqual(services.offset("liste", count: 9), 8)
        XCTAssertEqual(services.offset("liste", count: 8), 0)
        XCTAssertEqual(services.offset("liste", count: 0), 0)
    }

    func testPagerNamesTheRowsOnScreen() {
        XCTAssertEqual(WidgetPager.range(offset: 0, step: 4, count: 50), "1–4/50")
        XCTAssertEqual(WidgetPager.range(offset: 48, step: 4, count: 50), "49–50/50")
        XCTAssertEqual(WidgetPager.range(offset: 2, step: 1, count: 3), "3/3")
    }

    // MARK: - Buttons

    func testIntentsWriteWhatTheNextTimelineReads() async throws {
        let slot = "test.\(UUID().uuidString)"
        let choices = WidgetChoices.shared
        defer {
            choices.requestRefresh(slot)
            _ = choices.takeRefreshRequest(slot)
        }
        _ = try await ShowInWidgetIntent(slot: slot, value: 12).perform()
        XCTAssertEqual(choices.value(slot), 12)
        _ = try await RefreshWidgetIntent(slot: slot).perform()
        XCTAssertNil(choices.value(slot))
        XCTAssertTrue(choices.takeRefreshRequest(slot))
    }

    func testReadingMarksSurviveANewListFromTheApp() {
        let shared = fixture.services.shared
        let first = WidgetReadingItem(id: "a1", title: "ilk", pageCount: 3)
        let second = WidgetReadingItem(id: "b2", title: "ikinci", pageCount: 1)
        XCTAssertTrue(shared.replaceReadingList(with: [first, second]))
        XCTAssertFalse(shared.replaceReadingList(with: [first, second]))
        shared.setRead(true, id: "a1")
        shared.setRead(true, id: "yok")
        XCTAssertFalse(shared.replaceReadingList(with: [first, second]))
        XCTAssertTrue(shared.replaceReadingList(with: [first]))
        XCTAssertEqual(shared.readingList.map(\.isRead), [true])
        shared.setRead(false, id: "a1")
        XCTAssertEqual(shared.readingList.map(\.isRead), [false])
    }

    // MARK: - Contents

    func testTabsSwitchFeedsKeepTheirOwnPageAndReuseFreshLists() async {
        let site = WidgetFixture.Site(["/basliklar/gundem": topics(20), "/debe": debePage(12)])
        let services = fixture.services(at: clock, load: site.load)
        let first = await TabsContent.load(services, .systemMedium)
        XCTAssertEqual(first.tab, .popular)
        XCTAssertEqual(first.items.count, 20)

        services.choices.set(4, for: first.listSlot)
        services.choices.set(TabsContent.Tab.debe.rawValue, for: first.tabSlot)
        let debe = await TabsContent.load(services, .systemMedium)
        XCTAssertEqual(debe.tab, .debe)
        XCTAssertEqual(debe.items.count, 12)
        XCTAssertEqual(debe.offset, 0)
        let otherSize = await TabsContent.load(services, .systemLarge)
        XCTAssertEqual(otherSize.tab, .popular)

        services.choices.set(TabsContent.Tab.popular.rawValue, for: first.tabSlot)
        let back = await TabsContent.load(services, .systemMedium)
        XCTAssertEqual(back.offset, 4)
        XCTAssertEqual(site.requests, ["/basliklar/gundem", "/debe"])

        services.choices.requestRefresh(first.listSlot)
        let refreshed = await TabsContent.load(services, .systemMedium)
        XCTAssertEqual(refreshed.offset, 0)
        XCTAssertEqual(site.requests.count, 3)

        services.choices.set(TabsContent.Tab.following.rawValue, for: first.tabSlot)
        let following = await TabsContent.load(services, .systemMedium)
        XCTAssertTrue(following.items.isEmpty)
        XCTAssertEqual(site.requests.count, 3)
    }

    func testDebeShowsTheOpeningLinesOfTheChosenEntryAndLoadsThemOnce() async {
        let site = WidgetFixture.Site([
            "/debe": debePage(3), "/entry/1": entryPage("ilk satır<br/>ikinci"), "/entry/2": entryPage("diğeri"),
        ])
        let services = fixture.services(at: clock, load: site.load)
        let first = await DebeContent.load(services, .systemLarge)
        XCTAssertEqual(first.text, WidgetEntryText(title: "örnek başlık", text: "ilk satır\nikinci", author: "yazar"))
        services.choices.set(1, for: first.slot)
        let second = await DebeContent.load(services, .systemLarge)
        XCTAssertEqual(second.text?.text, "diğeri")
        services.choices.set(0, for: first.slot)
        _ = await DebeContent.load(services, .systemLarge)
        XCTAssertEqual(site.requests, ["/debe", "/entry/1", "/entry/2"])

        services.choices.set(2, for: first.slot)
        let missing = await DebeContent.load(services, .systemLarge)
        XCTAssertEqual(missing.item?.link, "/entry/3")
        XCTAssertNil(missing.text)
    }

    func testHistoryVisitsTheChosenYearAndNeverTheFuture() async {
        let site = WidgetFixture.Site(["/basliklar/tarihte-bugun?year=2010": topics(8)])
        let services = fixture.services(at: clock, load: site.load)
        let byDefault = await HistoryContent.load(services, .systemMedium)
        XCTAssertTrue((HistoryContent.firstYear...byDefault.lastYear).contains(byDefault.year))
        XCTAssertEqual(byDefault.currentYear, 2027)

        services.choices.set(2010, for: byDefault.slot)
        let chosen = await HistoryContent.load(services, .systemMedium)
        XCTAssertEqual(chosen.year, 2010)
        XCTAssertEqual(chosen.items.count, 8)
        let askedOnce = site.requests.count
        _ = await HistoryContent.load(services, .systemMedium)
        XCTAssertEqual(site.requests.count, askedOnce)

        services.choices.set(2090, for: byDefault.slot)
        let outside = await HistoryContent.load(services, .systemMedium)
        XCTAssertEqual(outside.year, byDefault.year)
        for _ in 0..<200 {
            XCTAssertNotEqual(chosen.randomYear, chosen.year)
            XCTAssertTrue((HistoryContent.firstYear...chosen.lastYear).contains(chosen.randomYear))
        }
    }

    func testDiceDrawFromBothListsWithoutRepeatingATopic() async throws {
        let site = WidgetFixture.Site([
            "/basliklar/gundem": topics(5), "/basliklar/bugun/1": topics(9, prefix: "bugün"),
        ])
        let services = fixture.services(at: clock, load: site.load)
        let content = await RandomContent.load(services, .systemSmall)
        XCTAssertEqual(content.items.count, 9)
        XCTAssertNotNil(content.item)
        for _ in 0..<100 {
            XCTAssertNotEqual(content.nextIndex, content.index)
            XCTAssertTrue(content.items.indices.contains(content.nextIndex))
        }
        services.choices.set(3, for: content.slot)
        let picked = await RandomContent.load(services, .systemSmall)
        XCTAssertEqual(picked.index, 3)
        let offline = await RandomContent.load(try WidgetFixture().services, .systemSmall)
        XCTAssertNil(offline.item)
    }

    func testPulseRanksTopicsByWhatArrivedSinceTheLastReading() async {
        let site = WidgetFixture.Site([
            "/basliklar/gundem": WidgetFixture.topicPage([("büyük", "1,2b"), ("hızlı", "40"), ("durgun", "90")]),
        ])
        let first = await PulseContent.load(fixture.services(at: clock, load: site.load), .systemMedium)
        XCTAssertEqual(first.rows.map(\.count), [1_200, 90, 40])
        XCTAssertNil(first.minutes)
        XCTAssertTrue(first.rows.allSatisfy { $0.growth == nil })

        site.pages["/basliklar/gundem"] = WidgetFixture.topicPage([
            ("büyük", "1,2b"), ("hızlı", "75"), ("durgun", "91"), ("yeni", "12"),
        ])
        let later = fixture.services(at: clock.addingTimeInterval(1_800), load: site.load)
        let second = await PulseContent.load(later, .systemMedium)
        XCTAssertEqual(second.rows.map(\.item.title), ["hızlı", "durgun", "büyük", "yeni"])
        XCTAssertEqual(second.rows.map(\.growth), [35, 1, 0, nil])
        XCTAssertEqual(second.minutes, 30)
    }

    func testReadingsCloseTogetherKeepTheOlderComparison() {
        let start = PulseReadings(counts: ["a": 10], takenAt: clock)
        XCTAssertEqual(start.adding(["a": 11], at: clock), start)
        let next = start.adding(["a": 20], at: clock.addingTimeInterval(1_800))
        let soon = next.adding(["a": 25], at: clock.addingTimeInterval(1_860))
        XCTAssertEqual(soon.previousCounts, ["a": 10])
        XCTAssertEqual(soon.counts, ["a": 25])
        let after = soon.adding(["a": 40], at: clock.addingTimeInterval(3_700))
        XCTAssertEqual(after.previousCounts, ["a": 25])
    }

    func testLockScreenWrapsAroundTheList() async {
        let site = WidgetFixture.Site(["/basliklar/gundem": topics(3)])
        let provider = LockProvider(services: fixture.services(at: clock, load: site.load))
        let first = await provider.entry(.accessoryRectangular)
        XCTAssertEqual(first.content.nextIndex, 1)
        provider.services.choices.set(2, for: first.content.slot)
        let last = await provider.entry(.accessoryRectangular)
        XCTAssertEqual(last.content.item?.title, "başlık 3")
        XCTAssertEqual(last.content.nextIndex, 0)
    }

    func testTheTimelineAsksForANewOneAfterTheRefreshInterval() async {
        let provider = WidgetContentProvider(
            services: fixture.services, sample: RandomContent.sample, content: RandomContent.load
        )
        let timeline = await provider.timeline(theme: .oled, family: .systemSmall)
        XCTAssertEqual(timeline.entries.map(\.theme), [.oled])
        XCTAssertEqual(timeline.policy, .after(clock.addingTimeInterval(WidgetServices.refreshInterval)))
    }

    func testOldCachedPagesAreRemoved() throws {
        let cache = fixture.services.cache
        cache.save(["eski"], for: "/basliklar/a?b=1", at: Date())
        XCTAssertEqual(cache.load([String].self, for: "/basliklar/a?b=1")?.value, ["eski"])
        cache.save(["yeni"], for: "yeni", at: Date().addingTimeInterval(WidgetCache.lifetime + 60))
        XCTAssertNil(cache.load([String].self, for: "/basliklar/a?b=1"))
    }

    // MARK: - Links and looks

    func testLinksOpenTheTopicTheSavedCopyOrTheLibrary() {
        XCTAssertEqual(WidgetLink.offline().absoluteString, "eksilik://offline")
        XCTAssertEqual(WidgetLink.offline(id: "00af").absoluteString, "eksilik://offline/00af")
        let entry = WidgetFeedItem(title: "a", subtitle: nil, metadata: nil, link: "/entry/12")
        XCTAssertEqual(WidgetLink.item(entry, fallback: "debe").absoluteString, "eksilik://entry/12")
    }

    private func debePage(_ count: Int) -> String {
        "<ul class='topic-list'>" + (1...count).map {
            "<li><a href='/entry/\($0)?debe=true'><span class='caption'>debe \($0)</span></a></li>"
        }.joined() + "</ul>"
    }

    private func entryPage(_ content: String) -> String {
        """
        <h1 id="title" data-title="örnek başlık" data-id="1"></h1><ul id="entry-item-list"><template></template>
        <li id="entry-item" data-id="1" data-author="yazar"><div class="content">\(content)</div></li></ul>
        """
    }
}
