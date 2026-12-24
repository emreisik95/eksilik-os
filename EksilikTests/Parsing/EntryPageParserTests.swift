import XCTest
#if canImport(EksilikApp)
@testable import EksilikApp
#else
@testable import EksilikCore
#endif

final class EntryPageParserTests: XCTestCase {

    func testParseEmptyHTML() {
        let page = EntryPageParser.parse(html: "", currentUsername: nil)
        XCTAssertTrue(page.entries.isEmpty)
        XCTAssertEqual(page.title, "")
    }

    func testParseTopicTitle() {
        let html = """
        <h1 id="title" data-title="test baslik" data-slug="test-baslik" data-id="12345">
            test baslik
        </h1>
        """

        let page = EntryPageParser.parse(html: html, currentUsername: nil)
        XCTAssertEqual(page.title, "test baslik")
        XCTAssertEqual(page.slug, "test-baslik")
        XCTAssertEqual(page.topicId, "12345")
    }

    func testParseEntries() {
        let html = """
        <h1 id="title" data-title="test" data-slug="test" data-id="1"></h1>
        <ul id="entry-item-list">
            <li data-favorite-count="5" data-isfavorite="true" data-author="yazar1" data-author-id="100">
            </li>
        </ul>
        <div class="content"><p>entry content</p></div>
        <a class="entry-date permalink" href="/entry/999">01.01.2024</a>
        """

        let page = EntryPageParser.parse(html: html, currentUsername: nil)
        XCTAssertEqual(page.entries.count, 1)
        XCTAssertEqual(page.entries[0].favoriteCount, 5)
        XCTAssertTrue(page.entries[0].isFavorited)
        XCTAssertEqual(page.entries[0].author.nick, "yazar1")
        XCTAssertEqual(page.entries[0].id, "999")
    }

    func testParseTrackedTopic() {
        let html = #"<a id="track-topic-link" data-tracked="1"></a>"#

        let page = EntryPageParser.parse(html: html, currentUsername: nil)

        XCTAssertTrue(page.isTracked)
    }

    func testParseKeepsTheReadersOwnVoteAndTheSeylerArticle() {
        let html = """
        <ul id="entry-item-list">
            <li data-id="9" data-author="amber" data-author-id="1" data-isliked="true" data-seyler-slug="orchard">
            <div class="content">a</div></li>
            <li data-id="10" data-author="birch" data-author-id="2" data-isdisliked="true" data-seyler-slug="">
            <div class="content">b</div></li>
        </ul>
        """
        let entries = EntryPageParser.parse(html: html, currentUsername: nil).entries
        XCTAssertEqual(entries.map(\.voteState), [.upvoted, .downvoted])
        XCTAssertEqual(entries.map(\.seylerSlug), ["orchard", nil])
    }
}
