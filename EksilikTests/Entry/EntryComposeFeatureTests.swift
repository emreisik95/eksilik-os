import XCTest
@testable import EksilikApp

@MainActor
final class EntryComposeFeatureTests: XCTestCase {
    private let link = "/yazi--123"

    private func drafts() throws -> EntryDraftStore {
        let suite = "ComposeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return EntryDraftStore(defaults: defaults)
    }

    private func model(store: EntryDraftStore, form: EntryFormFixture) -> EntryComposeViewModel {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        let client = HTTPClient(session: session) { await form.respond(to: $0) }
        return EntryComposeViewModel(topicLink: link, draftStore: store, entryService: EntryService(client: client))
    }

    func testDraftSurvivesSubmitFailureAndIsClearedOnlyAfterSuccessfulRetry() async throws {
        let store = try drafts()
        let form = EntryFormFixture()
        let composer = model(store: store, form: form)
        XCTAssertNil(composer.lastDraftSavedAt)
        await composer.submit()
        XCTAssertEqual(composer.error, "entry boş olamaz")
        composer.content = "ay 📖"
        let cursor = composer.insert(" & gün", at: NSRange(location: 5, length: 0))
        XCTAssertEqual(cursor.length, 0)
        XCTAssertEqual(composer.content, "ay 📖 & gün")
        XCTAssertNotNil(composer.lastDraftSavedAt)
        await composer.submit()
        XCTAssertEqual(composer.error, "entry formu henüz hazır değil")
        await composer.loadForm()
        XCTAssertTrue(composer.canSubmit)
        XCTAssertEqual(composer.topicTitle, "yazı")
        await composer.submit()
        XCTAssertFalse(composer.isSubmitted)
        XCTAssertEqual(composer.error, NetworkError.requestFailed(statusCode: 500).localizedDescription)
        let resumed = model(store: store, form: form)
        XCTAssertEqual(resumed.content, composer.content)
        await resumed.loadForm()
        await resumed.loadForm()
        await resumed.submit()
        XCTAssertTrue(resumed.isSubmitted)
        XCTAssertFalse(resumed.isSubmitting)
        XCTAssertNil(store.load(for: link))
        let requests = await form.requests
        XCTAssertEqual(requests.map(\.httpMethod), ["GET", "POST", "GET", "POST"])
        let last = try XCTUnwrap(requests.last)
        XCTAssertEqual(last.url?.path, "/entry/ekle")
        let body = try XCTUnwrap(last.httpBody.flatMap { String(data: $0, encoding: .utf8) })
        var parts = URLComponents()
        parts.percentEncodedQuery = body.replacingOccurrences(of: "+", with: "%20")
        let fields = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(fields, [
            "Content": "ay 📖 & gün", "Title": "yazı", "Id": "123",
            "ReturnUrl": "/yazi--123", "__RequestVerificationToken": "fixture",
        ])
    }

    func testMissingFieldsAndFailedFetchAllowFormRetryWithoutLosingDraft() async throws {
        let store = try drafts()
        let form = EntryFormFixture(formFailures: [500, 200])
        let composer = model(store: store, form: form)
        composer.content = "taslak"
        await composer.loadForm()
        XCTAssertEqual(composer.error, NetworkError.requestFailed(statusCode: 500).localizedDescription)
        await composer.loadForm()
        XCTAssertEqual(composer.error, "entry formu yüklenemedi")
        XCTAssertFalse(composer.canSubmit)
        await composer.loadForm()
        XCTAssertTrue(composer.canSubmit)
        XCTAssertNil(composer.error)
        composer.content = " "
        XCTAssertFalse(composer.canSubmit)
        XCTAssertNil(store.load(for: link))
    }
}

private actor EntryFormFixture {
    private(set) var requests: [URLRequest] = []
    private var formFailures: [Int]
    private var posted = false

    init(formFailures: [Int] = []) {
        self.formFailures = formFailures
    }

    func respond(to request: URLRequest) -> BrowserFetchResponse {
        requests.append(request)
        if request.httpMethod == "POST" {
            defer { posted = true }
            return BrowserFetchResponse(data: Data(), statusCode: posted ? 200 : 500, headers: [:])
        }
        if !formFailures.isEmpty {
            return BrowserFetchResponse(data: Data(), statusCode: formFailures.removeFirst(), headers: [:])
        }
        let html = """
            <input name="__RequestVerificationToken" value="fixture">
            <input name="Title" value="yazı"><input name="Id" value="123"><input name="ReturnUrl" value="/yazi--123">
            """
        return BrowserFetchResponse(data: Data(html.utf8), statusCode: 200, headers: [:])
    }
}
