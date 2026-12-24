import XCTest
@testable import EksilikApp

final class ProfileConnectionsTests: XCTestCase {
    func testProfileParserCapturesFollowerAndFollowingLinksFromCountAnchors() {
        let html = """
        <h1 id="user-profile-title" data-nick="sherlockun besinci sezonu"></h1>
        <ul id="user-entry-stats">
          <li><a href="/takipci/sherlockun-besinci-sezonu"><span id="user-follower-count">35</span> takipçi</a></li>
          <li><a href="/takip/sherlockun-besinci-sezonu"><span id="user-following-count">8</span> takip</a></li>
        </ul>
        """

        let profile = UserProfileParser.parse(html: html)

        XCTAssertEqual(profile.followerLink, "/takipci/sherlockun-besinci-sezonu")
        XCTAssertEqual(profile.followingLink, "/takip/sherlockun-besinci-sezonu")
    }

    func testConnectionParserReadsTheSitesFollowListAndDeduplicatesPeople() throws {
        let json = """
        [
          {"Id": 1, "Picture": "https://img.ekstat.com/profiles/altere.jpg", "AvatarUrl": null,
           "Nick": {"Value": "altere ses"}, "IsBuddy": true, "IsVerified": false, "IsFollowCurrentUser": true},
          {"Id": 2, "Picture": null, "AvatarUrl": "//ekstat.com/img/default-profile-picture-dark.svg",
           "Nick": {"Value": "ottoviii"}, "IsBuddy": false, "IsFollowCurrentUser": false},
          {"Id": 1, "Picture": null, "Nick": {"Value": "altere ses"}}
        ]
        """

        let people = try ProfileConnectionParser.parse(json: Data(json.utf8))

        XCTAssertEqual(people.map(\.username), ["altere ses", "ottoviii"])
        XCTAssertEqual(people.first?.profileLink, "/biri/altere-ses")
        XCTAssertEqual(people.first?.avatarURL, "https://img.ekstat.com/profiles/altere.jpg")
        XCTAssertEqual(people.first?.followsYou, true)
        XCTAssertEqual(people.first?.isFollowing, true)
        XCTAssertEqual(people.last?.followsYou, false)
        XCTAssertEqual(people.last?.isFollowing, false)
        XCTAssertNil(people.last?.avatarURL)
    }

    func testConnectionParserRejectsAPageThatIsNotAFollowList() {
        XCTAssertThrowsError(try ProfileConnectionParser.parse(json: Data("<ul id='follow-list'></ul>".utf8)))
        XCTAssertEqual(try ProfileConnectionParser.parse(json: Data("[]".utf8)), [])
    }

    func testConnectionEndpointsAskForTheListsBehindTheProfileLinks() {
        XCTAssertEqual(
            EksiEndpoint.profileConnections(path: "/takipci/sherlockun-besinci-sezonu").path,
            "/follower?nick=sherlockun-besinci-sezonu&pageIndex=1"
        )
        XCTAssertEqual(
            EksiEndpoint.profileConnections(path: "takip/sherlockun-besinci-sezonu", page: 3).path,
            "/following?nick=sherlockun-besinci-sezonu&pageIndex=3"
        )
    }

    func testConnectionListsAreAjaxRequests() throws {
        let request = try EksiRouter.buildRequest(for: .profileConnections(path: "/takipci/ay"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Requested-With"), "XMLHttpRequest")
        XCTAssertEqual(request.url?.query, "nick=ay&pageIndex=1")
    }

    func testOnlyTheAuthenticatedUsersProfileCanUpdateTheSettingsAvatar() {
        XCTAssertTrue(
            ProfileIdentityPolicy.matchesAuthenticatedUser(
                authenticatedUsername: "Sherlockun Beşinci Sezonu",
                profileUsername: " sherlockun beşinci sezonu "
            )
        )
        XCTAssertFalse(
            ProfileIdentityPolicy.matchesAuthenticatedUser(
                authenticatedUsername: "sherlockun beşinci sezonu",
                profileUsername: "altere ses"
            )
        )
    }
}
