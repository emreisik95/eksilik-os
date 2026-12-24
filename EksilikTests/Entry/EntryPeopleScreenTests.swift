import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class EntryPeopleScreenTests: XCTestCase {
    func testLikesAreListedWithTheNoteAboutNewAuthors() async throws {
        let site = SiteFixture([
            "/entry/begenenler?entryId=42": """
            <ul><li><a href="/biri/amber">@amber</a></li><li><a href="/biri/birch">@birch</a></li>
            <li class="separated"><a href="#">3 çaylak</a></li></ul>
            """,
        ])
        let service = EntryService(client: client(for: site))
        let window = try hostFixtureScreen(EntryUsersView(kind: .likes, entryID: "42", service: service), width: 390)
        try await waitForText("yazarlar", "amber", "birch", "3 caylak", in: window)
    }

    func testFavoritesListNewAuthorsSeparately() async throws {
        let site = SiteFixture([
            "/entry/favorileyenler?entryId=42": """
            <ul><li><a href="/biri/amber">@amber</a></li>
            <li class="separated"><a href="#" id="show-caylak-favs-link">2 çaylak</a></li></ul>
            """,
            "/entry/caylakfavorites?entryId=42": """
            <ul><li><a href="/biri/cedar">@cedar</a></li><li><a href="/biri/maple">@maple</a></li></ul>
            """,
        ])
        let service = EntryService(client: client(for: site))
        let window = try hostFixtureScreen(
            EntryUsersView(kind: .favorites, entryID: "42", service: service), width: 390
        )
        try await waitForText("yazarlar", "amber", "caylaklar", "cedar", "maple", in: window)
    }

    func testAnEmptyListAndAFailedOneSaySo() async throws {
        let empty = EntryService(client: client(for: SiteFixture(["/entry/begenenler?entryId=42": "<ul></ul>"])))
        try await waitForText("henuz kimse yok", in: hostFixtureScreen(
            EntryUsersView(kind: .likes, entryID: "42", service: empty), width: 390
        ))
        let missing = EntryService(client: client(for: SiteFixture()))
        let retry = L10n.Common.retry.lowercased().folding(options: .diacriticInsensitive, locale: .current)
        try await waitForText(retry, in: hostFixtureScreen(
            EntryUsersView(kind: .likes, entryID: "42", service: missing), width: 390
        ))
    }

    func testACollapsedEntryKeepsItsAuthorAndDate() async throws {
        let entry = Entry(
            id: "42", contentHTML: "saklanan metin", author: Author(id: "7", nick: "amber"),
            date: "24.12.2026 10:15", favoriteCount: 0, isFavorited: false, voteState: .none,
            authorId: "7", imageURLs: []
        )
        let window = try hostFixtureScreen(CollapsedEntryRow(entry: entry, onExpand: {}), width: 390)
        try await waitForText("amber", "24.12.2026", in: window)
        let lines = try await fixtureScreenText(window).map(\.text)
        XCTAssertFalse(lines.contains { $0.contains("saklanan") }, "\(lines)")
    }

    func testTheFilterTipCloses() async throws {
        var closed = 0
        let window = try hostFixtureScreen(
            EntryFilterSwipeOnboardingView { closed += 1 }.buttonStyle(HostedSelectionStyle()), width: 390
        )
        try await waitForText("filtreler arasinda gezin", in: window)
        let button = try XCTUnwrap(hostedViews(of: HostedSelectionButton.self, in: window).first)
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(closed, 1)
    }
}
