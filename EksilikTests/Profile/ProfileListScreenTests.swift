import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class ProfileListScreenTests: XCTestCase {
    private func screen(_ kind: ProfileExtraKind, _ html: String?) throws -> UIWindow {
        let http = HTTPClient(session: URLSession(configuration: .ephemeral)) { _ in
            BrowserFetchResponse(data: Data((html ?? "").utf8), statusCode: html == nil ? 404 : 200, headers: [:])
        }
        return try hostFixtureScreen(
            ProfileExtraView(kind: kind, username: "amber", service: UserService(client: http)), width: 390
        )
    }

    private func table(_ cell: String) -> String {
        "<table class=\"striped schedule-table\"><tbody><tr><td>\(cell)</td></tr></tbody></table>"
    }

    func testFavoriteAuthorsAndChannelsAreListed() async throws {
        let authors = try screen(.favoriteAuthors, table(#"<a href="/biri/amber-finch">amber finch</a>"#))
        try await waitForText("favori yazarlari", "amber finch", in: authors)
        let channels = try screen(.channels, table(
            #"<a class="index-link" href="/basliklar/kanal/spor">#spor</a><span title="12 entry">12</span>"#
        ))
        try await waitForText("spor", "12 entry", in: channels)
    }

    func testAnEmptyListAndAFailedOneSaySo() async throws {
        let empty = #"<div id="partial-index"><a href="/gundem--9">gündem</a></div><p>yok ki öyle bişey</p>"#
        try await waitForText("burada bir sey yok", in: screen(.requests, empty))
        let retry = L10n.Common.retry.lowercased().folding(options: .diacriticInsensitive, locale: .current)
        try await waitForText(retry, in: screen(.references, nil))
    }

    // MARK: - Entry actions

    private func entry(by author: String) -> UserProfile.ProfileEntry {
        var entry = UserProfile.ProfileEntry(
            id: "42", topicTitle: "ceviz ağacı", topicLink: "ceviz--42", contentHTML: "", author: author,
            authorId: "7", date: "24.12.2026", favoriteCount: 128, isFavorited: true, voteState: .upvoted,
            isPinned: true, imageURLs: []
        )
        entry.parsedContent = NSAttributedString(
            string: "gölgesi serin olur",
            attributes: [
                .font: UIFont.systemFont(ofSize: 17),
                .foregroundColor: UIColor(ThemeManager.activePalette().entryText.color),
            ]
        )
        entry.likeCount = 356
        entry.canEdit = author == "atlas"
        return entry
    }

    private func row(by author: String, signedInAs username: String?) throws -> UIWindow {
        let session = SessionManager(defaults: try temporaryDefaults(), clearLocalData: {})
        if let username { session.onLoginSuccess(username: username) }
        let http = client(for: SiteFixture())
        let model = UserProfileViewModel(
            username: author, userService: UserService(client: http), entryService: EntryService(client: http)
        )
        return try hostFixtureScreen(
            ProfileEntryRow(
                viewModel: model, entry: entry(by: author), onOpen: { _ in }, onOpenImages: { _, _ in }, onDelete: {}
            )
            .environmentObject(session),
            width: 390
        )
    }

    func testEntryCountsAreShownToGuestsAuthorsAndOtherReaders() async throws {
        var pictures = Set<Data>()
        for reader in [nil, "atlas", "birch"] {
            let window = try row(by: "atlas", signedInAs: reader)
            try await waitForText(
                "sabitlenmis entry", "ceviz agaci", "golgesi serin", "atlas", "128", "356", in: window
            )
            pictures.insert(try hostedPicture(of: window))
            window.isHidden = true
        }
        XCTAssertEqual(pictures.count, 3, "Guests, the author and other readers have different actions")
    }
}
