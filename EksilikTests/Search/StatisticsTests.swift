import XCTest
@testable import EksilikApp

final class StatisticsTests: XCTestCase {
    private static let index = """
        <nav><ul class="index-list"><li><a href="/gundem">menü</a></li></ul></nav>
        <div id="content-body"><h1>istatistikler</h1>
          <h3>entry'ler</h3>
          <ul class="index-list"><li><a href="/debe">dünün en beğenilenleri »</a></li>
            <li><a href="/istatistik/hafta">geçen haftanın
              en beğenilenleri</a></li><li><a href="https://example.com/">dışarı</a></li></ul>
          <h3>boş</h3><ul class="index-list"></ul>
          <h3>yazarlar</h3><ul class="index-list"><li><a href="/istatistik/yazarlar">yazarlar</a></li></ul>
        </div>
        """

    private static let list = """
        <div id="content-body"><h1>geçen hafta</h1><p>her pazartesi yenilenir</p>
          <ol class="stats topic-list">
            <li><a href="/?q=uzun%20yol%2f%23188"><span class="caption">uzun yol</span>
              <span class="value">1.204</span></a><div class="detail">ay</div></li>
            <li><a href="/biri/ay-isigi"><span class="caption">ay ışığı</span></a></li>
            <li><span class="caption">bağsız satır</span></li>
          </ol></div>
        """

    func testIndexKeepsSectionsAndOnlyTheSitesOwnLinks() throws {
        let sections = try XCTUnwrap(StatisticsParser.parseIndex(html: Self.index))
        XCTAssertEqual(sections.map(\.title), ["entry'ler", "yazarlar"])
        XCTAssertEqual(sections[0].links, [
            .init(title: "dünün en beğenilenleri", path: "/debe"),
            .init(title: "geçen haftanın en beğenilenleri", path: "/istatistik/hafta"),
        ])
        XCTAssertEqual(sections[0].links.map(Route.init(statistics:)), [
            .topicFeed(source: "debe"),
            .statistics(path: "/istatistik/hafta", title: "geçen haftanın en beğenilenleri"),
        ])
        XCTAssertNil(StatisticsParser.parseIndex(html: "<h1>bakım</h1>"))
    }

    func testListRowsLeadToTheirEntryOrAuthor() throws {
        let page = try XCTUnwrap(StatisticsParser.parseList(html: Self.list))
        XCTAssertEqual(page.heading, "geçen hafta")
        XCTAssertEqual(page.note, "her pazartesi yenilenir")
        XCTAssertEqual(page.rows.map(\.id), [1, 2, 3])
        XCTAssertEqual(page.rows.map(\.title), ["uzun yol", "ay ışığı", "bağsız satır"])
        XCTAssertEqual(page.rows.map(\.value), ["1.204", nil, nil])
        XCTAssertEqual(page.rows.map(\.detail), ["ay", nil, nil])
        XCTAssertEqual(page.rows.map { $0.target.flatMap(Route.init(statistics:)) }, [
            .entryById(id: "188"), .profile(username: "ay-isigi"), nil,
        ])
        XCTAssertNil(StatisticsParser.parseList(html: "<h1>bakım</h1>"))
    }

    func testEntryLinksAreReadEncodedOrNotAndSearchesStaySearches() {
        XCTAssertEqual(StatisticsParser.target(for: "/?q=ay/#42"), .entry(id: "42"))
        XCTAssertEqual(StatisticsParser.target(for: "/?q=ay%2F%2342"), .entry(id: "42"))
        XCTAssertEqual(StatisticsParser.target(for: "/?q=c%23"), .link("/?q=c%23"))
        XCTAssertNil(StatisticsParser.target(for: ""))
    }

    func testStatisticsAreRequestedAsDocumentsBecauseAjaxGetsAFragment() throws {
        for path in [nil, "/istatistik/hafta"] {
            let request = try EksiRouter.buildRequest(for: .statistics(path: path))
            XCTAssertNil(request.value(forHTTPHeaderField: "X-Requested-With"))
        }
    }

    func testServiceReadsBothPagesFromTheirAddresses() async throws {
        let site = SiteFixture(["/istatistik": Self.index, "/istatistik/hafta": Self.list])
        let service = TopicService(client: client(for: site))
        let sections = try await service.fetchStatisticsIndex()
        let page = try await service.fetchStatistics(path: sections[0].links[1].path)
        XCTAssertEqual(page.rows.count, 3)
        do {
            _ = try await service.fetchStatistics(path: "/istatistik")
            XCTFail("The index is not a list")
        } catch {
            XCTAssertEqual(error.localizedDescription, NetworkError.decodingFailed.localizedDescription)
        }
    }
}
