import SwiftUI
import XCTest
@testable import EksilikApp

final class ProfileRelationTests: XCTestCase {
    private func client(_ fetch: @escaping @Sendable (URLRequest) -> BrowserFetchResponse) -> HTTPClient {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return HTTPClient(session: session, browserFetch: { fetch($0) })
    }

    private static let profileHTML = """
        <h1 id="user-profile-title" data-nick="amber finch"><a href="/biri/amber-finch">amber finch</a></h1>
        <a id="buddy-link" data-added="true" data-add-url="/userrelation/addrelation/71?r=b">takip</a>
        <a id="button-mute-link" data-added="false" data-add-url="/userrelation/addrelation/71?r=u">sessiz</a>
        <a id="blocked-link" data-added="false" data-add-url="/userrelation/addrelation/71?r=m">engelle</a>
        """

    func testProfileCarriesTheRelationsThePageOffers() {
        let relations = UserProfileParser.parse(html: Self.profileHTML).relations
        XCTAssertEqual(relations.map(\.kind), [.follow, .mute, .block])
        XCTAssertEqual(relations.map(\.isActive), [true, false, false])
        XCTAssertEqual(Set(relations.map(\.authorID)), ["71"])
        XCTAssertTrue(UserProfileParser.parse(html: "<h1>me</h1>").relations.isEmpty)
    }

    func testAddingReportsTheSitesRefusalAndRemovingUsesItsOwnAddress() async throws {
        let api = UserService(client: client { request in
            XCTAssertEqual(request.httpMethod, "POST")
            let isAdding = request.url?.path == "/userrelation/addrelation/71"
            XCTAssertTrue(isAdding || request.url?.path == "/userrelation/removerelation/71")
            XCTAssertEqual(request.url?.query, isAdding ? "r=u" : "r=b")
            return BrowserFetchResponse(data: Data((isAdding ? "3" : "0").utf8), statusCode: 200, headers: [:])
        })
        try await api.setRelation(.follow, authorID: "71", isActive: false)
        do {
            try await api.setRelation(.mute, authorID: "71", isActive: true)
            XCTFail("Expected the limit to be reported")
        } catch let error as ProfileRelationError {
            XCTAssertEqual(error.message, ProfileRelationOutcome.failureMessage(for: "3"))
        }
    }

    func testOutcomeCodes() {
        XCTAssertNil(ProfileRelationOutcome.failureMessage(for: "0"))
        XCTAssertNil(ProfileRelationOutcome.failureMessage(for: "\"2\"\n"))
        for code in ["1", "3", "4", "5", "", "<html>"] {
            XCTAssertNotNil(ProfileRelationOutcome.failureMessage(for: code), code)
        }
    }

    @MainActor
    func testRelatedAuthorsPageUntilNothingNewArrivesAndARemovedAuthorLeavesTheList() async {
        let model = RelationListViewModel(service: UserService(client: client { request in
            if request.httpMethod == "POST" {
                return BrowserFetchResponse(data: Data("0".utf8), statusCode: 200, headers: [:])
            }
            let page = URLComponents(string: request.url?.absoluteString ?? "")?
                .queryItems?.first { $0.name == "pageIndex" }?.value
            let items = page == "1"
                ? #"{"Id":1,"Nick":{"Value":"amber"},"Picture":null},{"Id":2,"Nick":{"Value":"birch"},"Picture":null}"#
                : ""
            return BrowserFetchResponse(
                data: Data(#"{"Relations":{"Items":[\#(items)]}}"#.utf8), statusCode: 200, headers: [:]
            )
        }))
        await model.reload()
        XCTAssertEqual(model.authors.map(\.nick), ["amber", "birch"])
        XCTAssertTrue(model.hasMore)
        await model.loadMore()
        XCTAssertFalse(model.hasMore)
        await model.remove(model.authors[0])
        XCTAssertEqual(model.authors.map(\.nick), ["birch"])
        XCTAssertNil(model.actionError)
    }

    @MainActor
    func testAFailedRelationListIsNotShownAsAnEmptyOne() async {
        let model = RelationListViewModel(service: UserService(client: client { _ in
            BrowserFetchResponse(data: Data("<html></html>".utf8), statusCode: 200, headers: [:])
        }))
        await model.reload()
        XCTAssertNotNil(model.loadError)
        XCTAssertTrue(model.hasMore)
    }

    func testProfileExtraListsReadTheirRowsAndTellAnEmptyPageFromAnUnknownOne() {
        let authors = """
            <table class="striped schedule-table"><tbody><tr><td><a href="/biri/amber-finch">amber finch</a></td></tr>
            </tbody></table>
            """
        XCTAssertEqual(
            ProfileExtrasParser.parse(html: authors, kind: .favoriteAuthors)?.map(\.target), [.author("amber finch")]
        )
        let channels = """
            <table class="striped schedule-table"><tbody><tr><td>
            <a class="index-link" href="/basliklar/kanal/spor">#spor</a>
            <span title="12 entry">12</span></td></tr></tbody></table>
            """
        let channel = ProfileExtrasParser.parse(html: channels, kind: .channels)?.first
        XCTAssertEqual(channel?.target, .topicList(link: "/basliklar/kanal/spor"))
        XCTAssertEqual(channel?.detail, "12 entry")

        let sidebar = #"<div id="partial-index"><a href="/gundem--9">gündem</a></div>"#
        let empty = sidebar + "<p>yok ki öyle bişey</p>"
        XCTAssertEqual(ProfileExtrasParser.parse(html: empty, kind: .requests), [])
        XCTAssertNil(ProfileExtrasParser.parse(html: sidebar, kind: .requests))
        XCTAssertEqual(
            ProfileExtrasParser.parse(html: sidebar + #"<a href="/ukte--5">ukte</a>"#, kind: .requests)?.map(\.target),
            [.topic(link: "/ukte--5")]
        )
    }

    func testTopicCreatorIsAnAuthorOrTheSitesNote() {
        XCTAssertEqual(
            ProfileExtrasParser.parseTopicCreator(
                html: #"<div id="title-info"><a href="/biri/amber-finch">amber finch</a></div>"#
            ), .author("amber finch")
        )
        XCTAssertEqual(
            ProfileExtrasParser.parseTopicCreator(html: #"<div id="title-info"><span>taşınmış başlık</span></div>"#),
            .note("taşınmış başlık")
        )
        XCTAssertNil(ProfileExtrasParser.parseTopicCreator(html: ""))
    }

    @MainActor
    func testRelationListScreenShowsAuthors() async throws {
        let service = UserService(client: client { _ in
            BrowserFetchResponse(
                data: Data(#"{"Relations":{"Items":[{"Id":1,"Nick":{"Value":"amberfinch"},"Picture":null}]}}"#.utf8),
                statusCode: 200, headers: [:]
            )
        })
        let window = try hostFixtureScreen(RelationListsView(service: service), width: 390)
        try await Task.sleep(nanoseconds: 1_000_000_000)
        let lines = try await fixtureScreenText(window).map(\.text)
        XCTAssertTrue(lines.contains { $0.contains("amberfinch") }, "\(lines)")
    }

    @MainActor
    func testSignedInProfileOffersFollowingAndTheAuthorsOtherLists() async throws {
        let wasLoggedIn = SessionManager.shared.isLoggedIn
        SessionManager.shared.isLoggedIn = true
        defer { SessionManager.shared.isLoggedIn = wasLoggedIn }
        let html = Self.profileHTML.replacingOccurrences(of: #"data-added="true""#, with: #"data-added="false""#)
        let http = client { request in
            let isProfile = request.url?.path.hasPrefix("/biri/") == true
            return BrowserFetchResponse(
                data: Data((isProfile ? html : "<ul id='entry-item-list'></ul>").utf8), statusCode: 200, headers: [:]
            )
        }
        let model = UserProfileViewModel(
            username: "amber-finch", userService: UserService(client: http), entryService: EntryService(client: http)
        )
        await model.loadProfile()
        let window = try hostFixtureScreen(ProfileView(viewModel: model), width: 390)
        try await Task.sleep(nanoseconds: 500_000_000)
        let lines = try await fixtureScreenText(window).map { $0.text.lowercased() }
        XCTAssertTrue(lines.contains { $0.contains("takip et") }, "\(lines)")
        XCTAssertTrue(lines.contains { $0.contains("favori yazar") }, "\(lines)")
    }
}
