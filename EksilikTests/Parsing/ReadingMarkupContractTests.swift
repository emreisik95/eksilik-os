import XCTest
@testable import EksilikApp

final class ReadingMarkupContractTests: XCTestCase {
    func testEntriesKeepBodyPermalinkAndAvatarWithTheirOwningAuthor() throws {
        let html = """
            <aside><div class="content">outside the list</div>
            <a class="entry-date permalink" href="/entry/99">sidebar date</a></aside>
            <h1 id="title" data-title="Forest" data-slug="forest--72"></h1>
            <ul id="entry-item-list"><li data-author="first">
              <img src="//img.ekstat.com/profiles/default-profile-picture.svg">
            </li><li data-author="second"><img src="//img.ekstat.com/profiles/second.jpg">
              <div class="content">river notes<ul><li>nested citation</li></ul></div>
              <a class="entry-date permalink" href="/entry/72">Thursday</a>
            </li></ul>
            <a class="showall more-data" href="/forest--72?a=all">Earlier entries</a>
            """
        let page = EntryPageParser.parse(html: html, currentUsername: nil)
        XCTAssertEqual(page.entries.map(\.author.nick), ["first", "second"])
        XCTAssertEqual(page.entries.map(\.id), ["", "72"])
        XCTAssertEqual(page.entries.map(\.date), ["", "Thursday"])
        XCTAssertEqual(page.entries.map(\.author.avatarURL), [nil, "https://img.ekstat.com/profiles/second.jpg"])
        XCTAssertEqual(page.entries.first?.contentHTML, "")
        XCTAssertTrue(try XCTUnwrap(page.entries.last).contentHTML.contains("river notes"))
        XCTAssertEqual(page.showAllLinks.map(\.link), ["/forest--72?a=all"])
        XCTAssertEqual(page.showAllLinks.map(\.text), ["Earlier entries"])
        let profile = UserProfileParser.parseProfileEntries(html: html)
        XCTAssertEqual(profile.map(\.author), ["first", "second"])
        XCTAssertEqual(profile.map(\.id), ["", "72"])
        XCTAssertEqual(profile.map(\.date), ["", "Thursday"])
        XCTAssertEqual(profile.first?.contentHTML, "")
        XCTAssertTrue(try XCTUnwrap(profile.last).contentHTML.contains("river notes"))
    }

    func testSingleAuthorLegacyListAcceptsOnlyTheAdjacentBodyAndPermalinkPair() throws {
        let list = "<ul id='entry-item-list'><li data-author='Amber'></li></ul>"
        let body = "<div class='content'>Field diary</div>"
        let link = "<a class='entry-date permalink' href='/entry/42'>Monday</a>"
        let html = list + body + link
        let reader = try XCTUnwrap(EntryPageParser.parse(html: html, currentUsername: nil).entries.first)
        let profile = try XCTUnwrap(UserProfileParser.parseProfileEntries(html: html).first)
        XCTAssertEqual(reader.id, "42")
        XCTAssertEqual(reader.date, "Monday")
        XCTAssertTrue(reader.contentHTML.contains("Field diary"))
        XCTAssertEqual(profile.id, reader.id)
        XCTAssertEqual(profile.contentHTML, reader.contentHTML)
        let separated = EntryPageParser.parse(html: list + "<aside></aside>" + body + link, currentUsername: nil)
        XCTAssertEqual(separated.entries.first?.id, "")
        XCTAssertEqual(separated.entries.first?.contentHTML, "")
    }

    func testArticleImagesResolveRelativeToThePageAndRespectCaptionsAndInvalidSources() throws {
        let page = try XCTUnwrap(URL(string: "https://eksiseyler.com/field/story"))
        let html = """
            <article class="content-detail"><h1 class="content-title">Field guide</h1>
            <div class="cover-img"><img src="cover.jpg"></div>
            <div class="mashup-components"><div class="content-block"><div class="content-body">
            <section><ol><li>red</li><li> </li><li>blue</li></ol>
              <img src="images/marsh.jpg" alt="The marsh"><img src="file:///tmp/discard.jpg">
              <div class="medium-insert-images"><figure>
                <img data-src="/public/image-placeholder.png" src="../hill.jpg" alt="fallback caption">
                <figcaption> View from the hill </figcaption></figure>
                <figure><img data-src="/empty.png" alt="empty"></figure><figure></figure></div>
              <ul><li> </li></ul><div class="embed"><p>advert</p></div>
            </section></div></div></div></article>
            """
        let article = try XCTUnwrap(SeylerArticleParser.parse(html: html, sourceURL: page))
        XCTAssertEqual(article.imageURLs.map(\.absoluteString), [
            "https://eksiseyler.com/field/cover.jpg", "https://eksiseyler.com/field/images/marsh.jpg",
            "https://eksiseyler.com/hill.jpg",
        ])
        let directory = page.deletingLastPathComponent()
        XCTAssertEqual(article.blocks, [
            .list(["red", "blue"]),
            .image(url: directory.appendingPathComponent("images/marsh.jpg"), caption: "The marsh"),
            .image(url: directory.deletingLastPathComponent().appendingPathComponent("hill.jpg"),
                   caption: "View from the hill"),
        ])
    }

    func testProfileDecorationsUseNativePhotoAndBadgeSourcesAndRejectExternalFollowerLinks() {
        let html = """
            <h1 id='user-profile-title'> Amber Finch </h1><div id='verified-badge'></div>
            <div id='profile-logo'><img src='//img.ekstat.com/profiles/finch.jpg'></div>
            <a class='user-profile-badge-item' data-name='ornithologist'><img src='//img.ekstat.com/bird.png'></a>
            <a class='user-profile-badge-item' title='artist'><img src='https://img.ekstat.com/paint.png'></a>
            <a class='user-profile-badge-item' data-name='missing'></a>
            <a href='//elsewhere.example/follow'><span id='user-follower-count'>9</span></a>
            """
        let profile = UserProfileParser.parse(html: html)
        XCTAssertEqual(profile.nick, "Amber Finch")
        XCTAssertEqual(profile.avatarURL, "https://img.ekstat.com/profiles/finch.jpg")
        XCTAssertTrue(profile.isVerified)
        XCTAssertEqual(profile.badges.map(\.name), ["ornithologist", "artist"])
        XCTAssertEqual(profile.badges.map(\.imageURL), [
            "https://img.ekstat.com/bird.png", "https://img.ekstat.com/paint.png",
        ])
        XCTAssertEqual(profile.followerCount, 9)
        XCTAssertNil(profile.followerLink)
        XCTAssertTrue(UserProfileParser.parse(html: "").nick.isEmpty)
    }

    func testHomeTabReorderingRespectsGroupOrderAndSkipsHiddenOrUnavailableDestinations() throws {
        let order = HomeTabCatalog.defaultOrder
        let moved = HomeTabCatalog.moving(order, fromOffsets: IndexSet([1, 3, 100]), toOffset: order.count)
        XCTAssertEqual(moved, order.enumerated().filter { $0.offset != 1 && $0.offset != 3 }.map(\.element)
            + [order[1], order[3]])
        XCTAssertEqual(HomeTabCatalog.moving(order, fromOffsets: IndexSet(integer: 42), toOffset: 0), order)
        XCTAssertEqual(HomeTabCatalog.availableTabs(order: moved, visible: ["following"], isLoggedIn: false).map(\.id),
                       ["popular"])
        XCTAssertEqual(HomeTabCatalog.availableTabs(order: moved, visible: ["following"], isLoggedIn: true).map(\.id),
                       ["following"])
        XCTAssertEqual(HomeNavigationPolicy.step(horizontal: -64, vertical: 0), 1)
        XCTAssertEqual(HomeNavigationPolicy.step(horizontal: 80, vertical: 10), -1)
        XCTAssertNil(HomeNavigationPolicy.step(horizontal: 64, vertical: 50))
        XCTAssertNil(HomeNavigationPolicy.step(horizontal: 63, vertical: 0))
        XCTAssertEqual(HomeNavigationPolicy.adjacentTabID(in: moved, selected: moved[0], step: -1), moved[0])
        let last = try XCTUnwrap(moved.last)
        XCTAssertEqual(HomeNavigationPolicy.adjacentTabID(in: moved, selected: last, step: 1), last)
        XCTAssertEqual(HomeNavigationPolicy.adjacentTabID(in: moved, selected: "removed", step: 1), moved[0])
        XCTAssertEqual(HomeNavigationPolicy.adjacentTabID(in: [], selected: "popular", step: 1), "popular")
    }
}
