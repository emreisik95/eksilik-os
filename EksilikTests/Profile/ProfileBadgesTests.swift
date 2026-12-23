import XCTest
@testable import EksilikApp

final class ProfileBadgesTests: XCTestCase {
    private static let page = """
        <div id="badges-container">
          <ul id="selected-badges"><li data-id="7">
            <a class="user-profile-badge-item" data-id="7" data-name="kaşif" data-title="yeni  başlık açtı"
               data-link="/kasif-rozeti--12"><img class="selected-badge-image" src="//cdn.example.com/7.png"></a>
          </li><li data-id="0"></li></ul>
          <ul id="user-badges">
            <li class="badge-item selected-badge-item" data-id="7" data-owned="True">
              <a class="user-profile-badge-item" data-id="7" data-name="kaşif" data-title="yeni başlık açtı"
                 data-link="/kasif-rozeti--12"><img src="//cdn.example.com/7.png"></a><p>kaşif</p></li>
            <li class="badge-item" data-id="9" data-owned="True">
              <a class="user-profile-badge-item" data-id="9" data-title="" data-link=""></a><p>gece kuşu</p></li>
            <li class="badge-item" data-id="9" data-owned="True">
              <a class="user-profile-badge-item" data-id="9"></a><p>gece kuşu</p></li>
          </ul>
        </div>
        """

    func testFeaturedAndOwnedBadgesAreReadWithTheirPicturesAndLinks() throws {
        let badges = try XCTUnwrap(ProfileBadgesParser.parse(html: Self.page))
        let explorer = UserBadge(
            id: "7", name: "kaşif", detail: "yeni başlık açtı",
            imageURL: "https://cdn.example.com/7.png", link: "/kasif-rozeti--12"
        )
        XCTAssertEqual(badges.featured, [explorer])
        XCTAssertEqual(badges.all, [
            explorer,
            UserBadge(id: "9", name: "gece kuşu", detail: "", imageURL: nil, link: nil),
        ])
        XCTAssertFalse(badges.isEmpty)
    }

    func testAnAuthorWithoutBadgesDiffersFromAPageThatChanged() async throws {
        let empty = #"<div id="badges-container"><ul id="user-badges"></ul></div>"#
        XCTAssertEqual(ProfileBadgesParser.parse(html: empty)?.isEmpty, true)
        XCTAssertNil(ProfileBadgesParser.parse(html: "<h1>bakım</h1>"))

        let site = SiteFixture(["/rozetler/ay ışığı": empty, "/rozetler/bakım": "<h1>bakım</h1>"])
        let service = UserService(client: client(for: site))
        let badges = try await service.fetchBadges(username: "ay ışığı")
        XCTAssertTrue(badges.isEmpty)
        do {
            _ = try await service.fetchBadges(username: "bakım")
            XCTFail("A changed page must not read as an empty one")
        } catch {
            XCTAssertEqual(error.localizedDescription, NetworkError.decodingFailed.localizedDescription)
        }
    }
}
