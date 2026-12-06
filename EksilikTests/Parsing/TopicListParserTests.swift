import XCTest
#if canImport(EksilikApp)
@testable import EksilikApp
#else
@testable import EksilikCore
#endif

final class TopicListParserTests: XCTestCase {

    func testParseEmptyHTML() {
        let topics = TopicListParser.parse(html: "")
        XCTAssertTrue(topics.isEmpty)
    }

    func testParseTopicList() {
        let html = """
        <ul class="topic-list partial mobile">
            <li>
                <a href="/test-baslik--12345">
                    test baslik
                    <small>42</small>
                </a>
            </li>
            <li>
                <a href="/diger-baslik--67890">
                    diger baslik
                    <small>7</small>
                </a>
            </li>
        </ul>
        """

        let topics = TopicListParser.parse(html: html)
        XCTAssertEqual(topics.count, 2)
        XCTAssertEqual(topics[0].title, "test baslik")
        XCTAssertEqual(topics[0].entryCount, "42")
        XCTAssertEqual(topics[0].link, "/test-baslik--12345")
        XCTAssertEqual(topics[1].title, "diger baslik")
    }

    func testCountBadgesCannotRemoveMatchingDigitsFromTitlesOrBlockRules() {
        let html = """
            <ul class="topic-list">
            <li><a href="/formula--1">formula <em>1</em><small>1</small></a></li>
            <li><a href="/number--2"><span class="count detail"><b>23</b></span> 2023</a></li>
            <li><a href="/standalone--3">11</a></li>
            </ul>
            """
        let all = TopicListParser.parse(html: html)
        XCTAssertEqual(all.map(\.title), ["formula 1", "2023", "11"])
        XCTAssertEqual(all.map(\.entryCount), ["1", "23", ""])
        let filtered = TopicListParser.parse(html: html, isBlocked: { $0 == "formula 1" })
        XCTAssertEqual(filtered.map(\.title), ["2023", "11"])
    }

    func testBlockedTopicsFiltered() {
        let html = """
        <ul class="topic-list partial mobile">
            <li><a href="/good--1">good topic<small>5</small></a></li>
            <li><a href="/bad--2">bad topic<small>3</small></a></li>
        </ul>
        """

        let topics = TopicListParser.parse(html: html, blockedTopics: ["bad topic"])
        XCTAssertEqual(topics.count, 1)
        XCTAssertEqual(topics[0].title, "good topic")
    }
}
