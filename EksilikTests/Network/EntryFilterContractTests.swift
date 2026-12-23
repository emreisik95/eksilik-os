import XCTest
@testable import EksilikApp

final class EntryFilterContractTests: XCTestCase {
    func testEveryFilterRetainsItsMeaningAcrossPageChangesAndSerializedLinks() {
        let filters: [EntryFilter] = [
            .none, .dailyNice, .nice, .eksiseyler, .links, .images, .caylak, .niceWeek,
            .niceMonth, .nice3Months, .niceAllTime, .author("ışık & ay"), .search("📖 + tarih?"),
        ]
        for filter in filters {
            let base = TopicRequest(link: "/test--5?p=9&day=2025").applying(filter: filter)
            XCTAssertFalse(base.queryItems.contains { $0.name == "day" || $0.name == "p" })
            let expected: EntryFilter = filter == .nice ? .dailyNice : filter
            for page in [-1, 1, 35] {
                let reloaded = TopicRequest(link: "/" + base.settingPage(page).pathAndQuery)
                XCTAssertEqual(reloaded.entryFilter, expected, filter.displayName)
                XCTAssertEqual(reloaded.queryItems.first { $0.name == "p" }?.value, String(max(1, page)))
                XCTAssertEqual(reloaded.settingPage(nil), base)
            }
        }
    }

    func testIncomingDuplicateAndIncompleteParametersHaveStableFallbacks() {
        func resolve(_ query: String) -> EntryFilter {
            TopicRequest(link: "/test--5?" + query).entryFilter
        }
        XCTAssertEqual(resolve("a=search"), .none)
        XCTAssertEqual(resolve("a=find&keywords="), .none)
        XCTAssertEqual(resolve("a=unknown"), .none)
        XCTAssertEqual(resolve("a=nice&period=unknown"), .nice)
        XCTAssertEqual(resolve("a=find&A=nice&period=week&PERIOD=MONTH"), .niceMonth)
        XCTAssertEqual(resolve("a=find&keywords=http%3A%2F%2F"), .links)
    }
}
