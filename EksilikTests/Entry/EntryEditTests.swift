import XCTest
@testable import EksilikApp

@MainActor
final class EntryEditTests: XCTestCase {
    private static let form = """
        <form class="editform" action="/entry/duzelt/42" method="post">
          <input type="hidden" name="__RequestVerificationToken" value="t">
          <input type="hidden" name="Title" value="yazı"><input type="hidden" name="Id" value="42">
          <input type="hidden" name="ReturnUrl" value="/entry/42">
          <input type="hidden" name="InputStartTime" value="23.12.2026 10:00">
          <textarea name="Content">ilk satır\r\n(bkz: ay &amp; gün)</textarea>
        </form>
        """

    private static func topic(
        likes: Int, text: String = "okunan", flags: String = "share vote edit deleteself"
    ) -> String {
        """
        <h1 id="title" data-title="arşiv" data-slug="arsiv" data-id="1"></h1><ul id="entry-item-list">
        <li data-author="ay" data-author-id="3" data-likecount="\(likes)" data-flags="\(flags)">
        <div class="content">\(text)</div><a class="entry-date permalink" href="/entry/42">bugün</a></li></ul>
        """
    }

    private func composer(_ site: SiteFixture, drafts: EntryDraftStore) -> EntryComposeViewModel {
        EntryComposeViewModel(
            editing: "42", draftStore: drafts, entryService: EntryService(client: client(for: site))
        )
    }

    func testLikeCountAndOwnEntryActionsAreReadFromThePage() throws {
        let own = try XCTUnwrap(EntryPageParser.parse(html: Self.topic(likes: 12), currentUsername: nil).entries.first)
        XCTAssertEqual(own.likeCount, 12)
        XCTAssertTrue(own.canEdit && own.canDelete)
        let guest = Self.topic(likes: 0, flags: "share msg report vote entrymodlog favorite")
        let other = try XCTUnwrap(EntryPageParser.parse(html: guest, currentUsername: nil).entries.first)
        XCTAssertEqual(other.likeCount, 0)
        XCTAssertFalse(other.canEdit || other.canDelete)
    }

    func testLikeCountFollowsTheUsersVote() async throws {
        let site = SiteFixture(["/arsiv--1": Self.topic(likes: 3)])
        let model = EntryListViewModel(link: "/arsiv--1", entryService: EntryService(client: client(for: site)))
        await model.loadEntries()
        for (rate, likes) in [(1, 4), (-1, 3), (1, 4), (1, 3)] {
            await model.vote(for: try XCTUnwrap(model.entries.first), rate: rate)
            XCTAssertEqual(model.entries.first?.likeCount, likes)
        }
    }

    func testLikersAndFavouritersAreListedOnceWithTheSitesNote() async throws {
        let site = SiteFixture(["/entry/begenenler?entryId=42": """
            <ul><li><a href="/biri/ay">@ay</a></li><li><a href="/biri/gun-isigi">@gün ışığı</a></li>
            <li><a href="/biri/ay">@ay</a></li><li class="separated"><a href="#">3 çaylak</a></li></ul>
            """,
        ])
        let users = try await EntryService(client: client(for: site)).fetchUsers(.likes, entryID: "42")
        XCTAssertEqual(users, EntryUsers(nicks: ["ay", "gün ışığı"], note: "3 çaylak"))
    }

    func testRookiesWhoFavouritedAreFetchedWhenTheListPointsToThem() async throws {
        let list = """
            <ul><li><a href="/biri/ay">@ay</a></li>
            <li class="separated"><a href="#" id="show-caylak-favs-link">2 çaylak</a></li></ul>
            """
        let complete = SiteFixture([
            "/entry/favorileyenler?entryId=42": list,
            "/entry/caylakfavorites?entryId=42": """
                <ul><li><a href="/biri/su">@su</a></li><li><a href="/biri/tuz">@tuz</a></li></ul>
                """,
        ])
        let users = try await EntryService(client: client(for: complete)).fetchUsers(.favorites, entryID: "42")
        XCTAssertEqual(users.nicks, ["ay"])
        XCTAssertEqual(users.rookies, ["su", "tuz"])
        XCTAssertNil(users.note)
        XCTAssertEqual(users.matching("SU").rookies, ["su"])
        XCTAssertTrue(users.matching("yok").isEmpty)

        let partial = SiteFixture(["/entry/favorileyenler?entryId=42": list])
        let named = try await EntryService(client: client(for: partial)).fetchUsers(.favorites, entryID: "42")
        XCTAssertEqual(named.nicks, ["ay"])
        XCTAssertEqual(named.note, "2 çaylak", "Their number stays when the names cannot be loaded")
    }

    func testEditStartsFromTheWrittenTextAndSendsTheWholeForm() async throws {
        let site = SiteFixture(["/entry/duzelt/42": Self.form])
        let drafts = EntryDraftStore(defaults: try temporaryDefaults())
        let composer = composer(site, drafts: drafts)
        XCTAssertTrue(composer.isEditing)
        await composer.loadForm()
        XCTAssertEqual(composer.content, "ilk satır\n(bkz: ay & gün)")
        XCTAssertEqual(composer.topicTitle, "yazı")
        XCTAssertFalse(composer.canSubmit || composer.canRevert)

        composer.content += "!"
        XCTAssertTrue(composer.canSubmit && composer.canRevert)
        let saved = expectation(forNotification: .entryEdited, object: nil) { $0.object as? String == "42" }
        await composer.submit()
        await fulfillment(of: [saved], timeout: 1)
        XCTAssertTrue(composer.isSubmitted)
        XCTAssertNil(drafts.load(for: composer.topicLink))

        let requests = await site.requests
        let post = try XCTUnwrap(requests.last)
        XCTAssertEqual(post.httpMethod, "POST")
        XCTAssertEqual(post.url?.path, "/entry/duzelt/42")
        let body = try XCTUnwrap(post.httpBody.flatMap { String(data: $0, encoding: .utf8) })
        var parts = URLComponents()
        parts.percentEncodedQuery = body.replacingOccurrences(of: "+", with: "%20")
        let fields = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(fields, [
            "Content": "ilk satır\n(bkz: ay & gün)!", "Title": "yazı", "Id": "42", "ReturnUrl": "/entry/42",
            "InputStartTime": "23.12.2026 10:00", "__RequestVerificationToken": "t",
        ])
    }

    func testARefusedEditKeepsTheDraftAndRevertDropsIt() async throws {
        let site = SiteFixture(["/entry/duzelt/42": Self.form], postBody: Self.form)
        let drafts = EntryDraftStore(defaults: try temporaryDefaults())
        let first = composer(site, drafts: drafts)
        await first.loadForm()
        first.content = "yeni hali"
        await first.submit()
        XCTAssertFalse(first.isSubmitted)
        XCTAssertEqual(first.error, EntryEditError.refused.localizedDescription)

        let resumed = composer(site, drafts: drafts)
        await resumed.loadForm()
        XCTAssertEqual(resumed.content, "yeni hali")
        resumed.revert()
        XCTAssertEqual(resumed.content, "ilk satır\n(bkz: ay & gün)")
        XCTAssertNil(drafts.load(for: resumed.topicLink))
    }

    func testAnEntryThatCannotBeEditedSaysSo() async throws {
        let site = SiteFixture(["/entry/duzelt/42": "<h1>olmaz</h1>"])
        let composer = composer(site, drafts: EntryDraftStore(defaults: try temporaryDefaults()))
        await composer.loadForm()
        XCTAssertEqual(composer.error, "bu entry düzenlenemiyor")
        XCTAssertFalse(composer.canSubmit)
    }

    func testRefreshAfterAnEditReplacesOnlyThatEntry() async throws {
        let site = SiteFixture([
            "/arsiv--1": Self.topic(likes: 3),
            "/entry/42": Self.topic(likes: 5, text: "düzeltilmiş"),
        ])
        let model = EntryListViewModel(link: "/arsiv--1", entryService: EntryService(client: client(for: site)))
        await model.loadEntries()
        await model.refreshEntry(id: "7")
        XCTAssertEqual(model.entries.first?.likeCount, 3)
        await model.refreshEntry(id: "42")
        XCTAssertEqual(model.entries.count, 1)
        XCTAssertEqual(model.entries.first?.likeCount, 5)
        XCTAssertTrue(model.entries.first?.parsedContent?.string.contains("düzeltilmiş") == true)
        XCTAssertNil(model.actionError)
    }

    func testDownloadsMadeBeforeLikeCountsStillOpen() throws {
        let json = """
            {"id":"42","contentHTML":"a","authorNick":"ay","authorID":"3",
             "date":"bugün","favoriteCount":1,"imageURLs":[]}
            """
        let entry = try JSONDecoder().decode(OfflineEntry.self, from: Data(json.utf8))
        XCTAssertNil(entry.likeCount)
        let kept = try JSONDecoder().decode(
            OfflineEntry.self,
            from: JSONEncoder().encode(OfflineEntry(
                id: "1", contentHTML: "", authorNick: "", authorID: "", authorAvatarURL: nil,
                date: "", favoriteCount: 0, likeCount: 9, imageURLs: []
            ))
        )
        XCTAssertEqual(kept.likeCount, 9)
    }
}
