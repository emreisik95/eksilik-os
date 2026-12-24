import XCTest
import SwiftUI
@testable import EksilikApp

final class InternalLinkPolicyTests: XCTestCase {
    func testTopicLookupUsesQueryEncodingInsteadOfInventingASlug() {
        XCTAssertEqual(
            InternalLinkPolicy.topicLookupLink(for: "swift & ios"),
            "?q=swift%20%26%20ios"
        )
        XCTAssertEqual(
            InternalLinkPolicy.topicLookupLink(for: "valla mı lan"),
            "?q=valla%20m%C4%B1%20lan"
        )
    }

    func testBkzURLsResolveThroughCanonicalTopicLookup() {
        XCTAssertEqual(
            InternalLinkPolicy.destination(
                for: "applewebdata://5E9E913A-50CE-4B18-8504-A9F1669BE324/?q=valla%20mi%20lan"
            ),
            .topicLookup(query: "valla mi lan")
        )
        XCTAssertEqual(
            InternalLinkPolicy.destination(for: "/?q=swift+ios"),
            .topicLookup(query: "swift ios")
        )
    }

    func testKnownInternalPathsResolveToTypedDestinations() {
        XCTAssertEqual(
            InternalLinkPolicy.destination(for: "https://eksisozluk.com/biri/sherlockun%20besinci%20sezonu"),
            .profile(username: "sherlockun besinci sezonu")
        )
        XCTAssertEqual(
            InternalLinkPolicy.destination(for: "/entry/12345"),
            .entry(id: "12345")
        )
        XCTAssertEqual(
            InternalLinkPolicy.destination(for: "/sherlockun-besinci-sezonu--5088471?a=nice"),
            .topic(link: "sherlockun-besinci-sezonu--5088471?a=nice")
        )
    }

    func testMalformedAndExternalLinksAreRejected() {
        XCTAssertNil(InternalLinkPolicy.destination(for: ""))
        XCTAssertNil(InternalLinkPolicy.destination(for: "/?q="))
        XCTAssertNil(InternalLinkPolicy.destination(for: "javascript:alert(1)"))
        XCTAssertNil(InternalLinkPolicy.destination(for: "https://example.com/entry/123"))
        XCTAssertNil(InternalLinkPolicy.destination(for: "//example.com/entry/123"))
        XCTAssertNil(InternalLinkPolicy.destination(for: "/entry/not-a-number"))
    }

    @MainActor
    func testSidebarSelectionReplacesDetailNavigationHistory() {
        let coordinator = NavigationCoordinator()
        coordinator.show(.entryById(id: "123"))
        coordinator.push(.profile(username: "ornek yazar"))
        XCTAssertEqual(coordinator.path.count, 2)

        let anotherEntry = Route.entryById(id: "456")
        coordinator.show(anotherEntry)

        XCTAssertEqual(coordinator.path, NavigationPath([anotherEntry]))
        coordinator.push(.profile(username: "okur"))
        coordinator.pop()
        XCTAssertEqual(coordinator.path, NavigationPath([anotherEntry]))
        coordinator.popToRoot()
        coordinator.pop()
        XCTAssertTrue(coordinator.path.isEmpty)
    }

    @MainActor
    func testEntryRowRoutesAuthorsTopicsAndEntriesThroughTheOwningStack() async {
        let author = Author(id: "42", nick: "ornek yazar")
        let entry = Entry(
            id: "123",
            contentHTML: "örnek entry",
            author: author,
            date: "",
            favoriteCount: 0,
            isFavorited: false,
            voteState: .none,
            authorId: author.id,
            imageURLs: []
        )
        var routes = [Route]()
        let row = EntryRowView(
            entry: entry,
            isEven: true,
            onNavigate: { routes.append($0) },
            onFavorite: {},
            onUpvote: {},
            onDownvote: {},
            onOpenImages: { _, _ in }
        )

        row.openAuthor()
        await row.openInternalLink("/?q=swift+ios")
        await row.openInternalLink("/g%C3%BCndem--123?a=nice")
        await row.openInternalLink("/biri/ba%C5%9Fka%20yazar")
        await row.openInternalLink("/entry/424242")
        await row.openInternalLink("https://example.com/entry/123")

        XCTAssertEqual(routes, [
            .profile(username: "ornek yazar"),
            .entryList(link: "?q=swift%20ios", title: "swift ios"),
            .entryList(link: "gündem--123?a=nice", title: ""),
            .profile(username: "başka yazar"),
            .entryById(id: "424242"),
        ])
    }
}
