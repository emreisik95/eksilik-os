import SwiftUI
import XCTest
@testable import EksilikApp

final class AdvancedSearchTests: XCTestCase {
    private func items(_ query: AdvancedSearchQuery, page: Int = 1) -> [String: String] {
        let components = URLComponents(string: "https://eksisozluk.com" + query.path(page: page))
        return Dictionary(
            (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 }
        )
    }

    func testEveryChoiceReachesTheAddressEncoded() {
        var query = AdvancedSearchQuery()
        XCTAssertFalse(query.isSearchable)
        query.keywords = " c++ & şeker "
        query.author = "amber finch"
        query.niceOnly = true
        query.sort = .count
        XCTAssertTrue(query.isSearchable)
        XCTAssertTrue(query.path(page: 1).contains("c%2B%2B%20%26%20%C5%9Feker"))
        let sent = items(query, page: 2)
        XCTAssertEqual(sent["SearchForm.Author"], "amber finch")
        XCTAssertEqual(sent["SearchForm.NiceOnly"], "true")
        XCTAssertEqual(sent["SearchForm.FavoritedOnly"], "false")
        XCTAssertEqual(sent["SearchForm.SortOrder"], "Count")
        XCTAssertEqual(sent["p"], "2")
        XCTAssertNil(items(query)["p"])
    }

    func testAReversedDateRangeIsReadTheRightWayRound() throws {
        let calendar = Calendar(identifier: .gregorian)
        var query = AdvancedSearchQuery()
        query.from = calendar.date(from: DateComponents(year: 2024, month: 5, day: 9))
        query.until = calendar.date(from: DateComponents(year: 2023, month: 1, day: 2))
        XCTAssertEqual(items(query)["SearchForm.When.From"], "2023-01-02")
        XCTAssertEqual(items(query)["SearchForm.When.To"], "2024-05-09")
    }

    @MainActor
    func testResultsStopWhenThePageRepeatsItself() async {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        let html = #"<ul class="topic-list"><li><a href="/orchard--42">orchard<small>1</small></a></li></ul>"#
        let service = TopicService(client: HTTPClient(session: session, browserFetch: { _ in
            BrowserFetchResponse(data: Data(html.utf8), statusCode: 200, headers: [:])
        }))
        var query = AdvancedSearchQuery()
        query.keywords = "orchard"
        let model = AdvancedSearchResultsViewModel(query: query, service: service)
        await model.loadMore()
        XCTAssertEqual(model.topics.map(\.title), ["orchard"])
        XCTAssertTrue(model.hasMore)
        await model.loadMore()
        XCTAssertEqual(model.topics.count, 1)
        XCTAssertFalse(model.hasMore)
    }

    @MainActor
    func testSearchFormOffersTheSitesFilters() async throws {
        let window = try hostFixtureScreen(AdvancedSearchView(), width: 390)
        try await Task.sleep(nanoseconds: 500_000_000)
        let lines = try await fixtureScreenText(window).map(\.text)
        XCTAssertTrue(lines.contains { $0.contains("yazar") }, "\(lines)")
        XCTAssertTrue(lines.contains { $0.contains("favori") }, "\(lines)")
    }
}
