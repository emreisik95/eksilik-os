import XCTest
@testable import EksilikApp

final class WidgetFeedParserTests: XCTestCase {
    func testTopicParserExtractsTitleCountAndLink() {
        let html = """
        <ul class="topic-list partial">
          <li><a href="/swiftui-ve-hayat--42">swiftui ve hayat <small>18</small></a></li>
          <li><a href="/ikinci-baslik--43">ikinci başlık</a></li>
        </ul>
        """

        let items = WidgetFeedParser.parseTopics(html: html)

        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0], WidgetFeedItem(title: "swiftui ve hayat", subtitle: nil, metadata: "18", link: "/swiftui-ve-hayat--42"))
        XCTAssertEqual(items[1].title, "ikinci başlık")
    }

    func testMultilineCountBadgesPreserveDigitsInTheTitleAndSanitizeEmptyLabels() {
        let html = """
            <ul class='topic-list'><a href='/formula--1'>Formula <em>1</em><SMALL>
            1</SMALL></a><a href='/blank'><small>9</small></a>
            <a href='/season'>Season 2<small>  </small></a></ul>
            """
        let topics = WidgetFeedParser.parseTopics(html: html)
        XCTAssertEqual(topics.map(\.title), ["Formula 1", "Season 2"])
        XCTAssertEqual(topics.map(\.metadata), ["1", nil])
    }

    func testDebeParserCreatesDirectEntryLinks() {
        let html = """
        <ul>
          <li><a href="/entry/185088056?debe=true"><span class="caption">gecenin entrysi</span></a></li>
        </ul>
        """

        let items = WidgetFeedParser.parseDebe(html: html)

        XCTAssertEqual(items, [WidgetFeedItem(title: "gecenin entrysi", subtitle: "debe", metadata: nil, link: "/entry/185088056")])
    }

    func testListsKeepOnePageOfRowsHoweverManyOtherLinksComeFirst() {
        let menu = (1...60).map { "<a href='/menu\($0)'>menü</a>" }.joined()
        let entries = (1...60).map { "<a href='/entry/\($0)'><span class='caption'>e\($0)</span></a>" }.joined()
        XCTAssertEqual(WidgetFeedParser.parseDebe(html: menu + entries).map(\.title), (1...50).map { "e\($0)" })
        let topics = (1...60).map { "<a href='/t--\($0)'>t\($0)</a>" }.joined()
        XCTAssertEqual(WidgetFeedParser.parseTopics(html: "topic-list" + topics).count, 50)
    }

    func testEntryPageGivesTitleTextAndAuthorOfTheFirstEntry() {
        let html = """
        <h1 id="title" data-title="çay &amp; simit"></h1><ul id="entry-item-list">
        <template><div class="ad">reklam</div></template>
        <li data-id="1" data-author="okur">
        <div class="content">bir <a class="b" href="/?q=x">bkz</a><br/><br/>iki</div></li>
        <li data-author="sonraki"><div class="content">üç</div></li></ul>
        """
        XCTAssertEqual(
            WidgetFeedParser.parseEntry(html: html),
            WidgetEntryText(title: "çay & simit", text: "bir bkz\niki", author: "okur")
        )
        XCTAssertNil(WidgetFeedParser.parseEntry(html: "<div class='content'>liste yok</div>"))
    }

    func testCountsReadTheSitesShortFormForThousands() {
        for (label, count) in [("54", 54), ("1.204", 1_204), ("1,2b", 1_200), ("12b", 12_000), (" 7 ", 7)] {
            XCTAssertEqual(WidgetFeedParser.count(label), count, label)
        }
        for label in [nil, "", "b", "çok"] as [String?] { XCTAssertNil(WidgetFeedParser.count(label)) }
    }

    func testParserRejectsMarkupWithoutFeedRows() {
        XCTAssertTrue(WidgetFeedParser.parseTopics(html: "<html><body>giriş yap</body></html>").isEmpty)
        XCTAssertTrue(WidgetFeedParser.parseDebe(html: "<html></html>").isEmpty)
    }

    func testTopicParserDecodesApostropheEntityVariants() {
        let html = """
        <ul class="topic-list">
          <li><a href="/bir--1">türkiye&apos;nin gündemi</a></li>
          <li><a href="/iki--2">izmir&#x27;de akşam</a></li>
          <li><a href="/uc--3">ankara&#8217;da sabah</a></li>
          <li><a href="/dort--4">ekşi&rsquo;de bugün</a></li>
        </ul>
        """

        let titles = WidgetFeedParser.parseTopics(html: html).map(\.title)

        XCTAssertEqual(titles, [
            "türkiye'nin gündemi",
            "izmir'de akşam",
            "ankara’da sabah",
            "ekşi’de bugün",
        ])
    }
}
