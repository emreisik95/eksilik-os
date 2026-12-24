import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class AdvancedSearchResultsScreenTests: XCTestCase {
    private func results(_ pages: [String?]) throws -> UIWindow {
        let site = PageSequence(pages)
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        let http = HTTPClient(session: session) { _ in await site.next() }
        var query = AdvancedSearchQuery()
        query.keywords = "orchard"
        let model = AdvancedSearchResultsViewModel(query: query, service: TopicService(client: http))
        return try hostFixtureScreen(
            AdvancedSearchResultsView(viewModel: model).buttonStyle(HostedSelectionStyle()), width: 390
        )
    }

    private func page(_ title: String, id: Int) -> String {
        "<ul class=\"topic-list\"><li><a href=\"/\(title)--\(id)\">\(title)<small>12</small></a></li></ul>"
    }

    func testAFailedPageKeepsTheResultsAndCanBeRetried() async throws {
        let window = try results([page("orchard", id: 42), nil, page("walnut", id: 43)])
        try await waitForText("orchard", "kalanini yeniden dene", in: window)
        let retry = try XCTUnwrap(hostedViews(of: HostedSelectionButton.self, in: window).last)
        retry.sendActions(for: .touchUpInside)
        try await waitForText("orchard", "walnut", in: window)
    }

    func testASearchWithoutResultsSaysSo() async throws {
        try await waitForText("aramana uyan baslik yok", in: results(["<ul class=\"topic-list\"></ul>"]))
    }
}

/// Answers each request with the next page, nil being a server error; the last page repeats.
private actor PageSequence {
    private var pages: [String?]

    init(_ pages: [String?]) { self.pages = pages }

    func next() -> BrowserFetchResponse {
        let page = pages.count > 1 ? pages.removeFirst() : pages.first ?? nil
        return BrowserFetchResponse(data: Data((page ?? "").utf8), statusCode: page == nil ? 500 : 200, headers: [:])
    }
}
