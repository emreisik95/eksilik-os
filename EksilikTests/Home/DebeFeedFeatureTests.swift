import XCTest
@testable import EksilikApp

private func debeList(_ ids: String...) -> String {
    let items = ids.map { id in
        "<li><a href='/entry/\(id)?debe=true'><span class='caption'>başlık \(id)</span></a></li>"
    }.joined()
    return "<ul class='topic-list'>\(items)</ul>"
}

private let debeDetail = """
    <ul id='entry-item-list'><li data-author='yazar'><div class='content'>yorum</div>
    <a class='entry-date permalink' href='/entry/1'>dün</a></li></ul>
    """

@MainActor
final class DebeFeedFeatureTests: XCTestCase {
    private func model(_ fetch: @escaping @Sendable (URLRequest) async -> BrowserFetchResponse) -> DebeViewModel {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        return DebeViewModel(client: HTTPClient(session: session, browserFetch: { await fetch($0) }))
    }

    func testExpandingAnotherEntryCollapsesTheFirstAndCachesItsRenderedDetail() async throws {
        let record = HomeRequests()
        let view = model { request in
            _ = await record.record(request)
            return request.url?.path == "/debe" ? homeReply(debeList("1", "2")) : homeReply(debeDetail)
        }
        await view.loadDebe()
        let first = try XCTUnwrap(view.entries.first)
        let second = try XCTUnwrap(view.entries.last)
        XCTAssertEqual(view.entries.map(\.topicTitle), ["başlık 1", "başlık 2"])
        await view.toggle(first)
        XCTAssertEqual(view.entries.map(\.isExpanded), [true, false])
        XCTAssertTrue(view.entries[0].parsedContent?.string.contains("yorum") == true)
        XCTAssertEqual(view.entries[0].date, "dün")
        XCTAssertEqual(view.entries[0].authorNick, "yazar")
        await view.toggle(second)
        XCTAssertEqual(view.entries.map(\.isExpanded), [false, true])
        await view.toggle(second)
        XCTAssertEqual(view.entries.map(\.isExpanded), [false, false])
        await view.toggle(first)
        await view.toggle(DebeEntry(id: "yok", topicTitle: "", entryLink: ""))
        let paths = await record.paths
        XCTAssertEqual(paths, ["/debe", "/entry/1", "/entry/2"])
    }

    func testRefreshWhileDetailIsLoadingCannotWriteToReplacementRowOrClearItsRequest() async throws {
        let record = HomeRequests()
        let pause = HomePause()
        let started = expectation(description: "original detail began")
        let view = model { request in
            let attempt = await record.record(request)
            if request.url?.path == "/debe" { return homeReply(debeList(attempt == 1 ? "1" : "2")) }
            if request.url?.path == "/entry/1" { await pause.wait(started) }
            return homeReply(debeDetail)
        }
        await view.loadDebe()
        let original = try XCTUnwrap(view.entries.first)
        let pending = Task { await view.toggle(original) }
        await fulfillment(of: [started], timeout: 5)
        await view.toggle(original)
        await view.toggle(original)
        await view.loadDebe()
        await pause.release()
        await pending.value
        let replacement = try XCTUnwrap(view.entries.first)
        XCTAssertEqual(replacement.id, "2")
        XCTAssertNil(replacement.parsedContent)
        XCTAssertFalse(replacement.isExpanded)
        let paths = await record.paths
        XCTAssertEqual(paths.filter { $0 == "/entry/1" }.count, 1)
        XCTAssertNil(view.error)
    }

    func testStaleListFailureCannotReplaceSuccessfulRefresh() async {
        let record = HomeRequests()
        let pause = HomePause()
        let started = expectation(description: "original list began")
        let view = model { request in
            let attempt = await record.record(request)
            if attempt == 1 {
                await pause.wait(started)
                return homeReply("", status: 500)
            }
            return homeReply(debeList("3"))
        }
        let first = Task { await view.loadDebe() }
        await fulfillment(of: [started], timeout: 5)
        XCTAssertTrue(view.isLoading)
        await view.loadDebe()
        await pause.release()
        await first.value
        XCTAssertEqual(view.entries.map(\.id), ["3"])
        XCTAssertFalse(view.isLoading)
        XCTAssertNil(view.error)
    }

    func testFailedAndEmptyDetailsCanBeRetriedAfterCollapsing() async throws {
        let record = HomeRequests()
        let view = model { request in
            let attempt = await record.record(request)
            if request.url?.path == "/debe" {
                return attempt == 1 ? homeReply("", status: 500) : homeReply(debeList("1"))
            }
            switch attempt {
            case 1: return homeReply("", status: 500)
            case 2: return homeReply("<h1>detay yok</h1>")
            default: return homeReply(debeDetail)
            }
        }
        await view.loadDebe()
        XCTAssertNotNil(view.error)
        XCTAssertFalse(view.isLoading)
        await view.loadDebe()
        XCTAssertNil(view.error)
        let entry = try XCTUnwrap(view.entries.first)
        await view.toggle(entry)
        XCTAssertNotNil(view.error)
        XCTAssertNil(view.entries.first?.parsedContent)
        await view.toggle(entry)
        await view.toggle(entry)
        XCTAssertNil(view.entries.first?.contentHTML)
        await view.toggle(entry)
        await view.toggle(entry)
        XCTAssertTrue(view.entries.first?.parsedContent?.string.contains("yorum") == true)
        XCTAssertNil(view.error)
    }
}
