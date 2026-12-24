import Foundation
import XCTest

/// Widget services with their own storage and no network.
final class WidgetFixture {
    private let suite = "WidgetFixture.\(UUID().uuidString)"
    private let folder: URL
    let services: WidgetServices

    init(now: Date = Date(timeIntervalSince1970: 1_800_000_000)) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        services = WidgetServices(
            snapshots: WidgetSnapshotStore(defaults: defaults),
            cache: WidgetCache(folder: folder),
            choices: WidgetChoices(defaults: defaults, now: { now }),
            shared: WidgetSharedState(defaults: defaults),
            now: { now },
            load: { _ in throw URLError(.notConnectedToInternet) }
        )
    }

    func services(
        at now: Date, load: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) -> WidgetServices {
        var services = services
        services.now = { now }
        services.choices.now = { now }
        services.load = load
        return services
    }

    func remove() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Answers by path and records what was asked for.
    final class Site {
        private let lock = NSLock()
        private var asked: [String] = []
        var pages: [String: String]

        init(_ pages: [String: String]) { self.pages = pages }

        var requests: [String] { lock.withLock { asked } }

        func load(_ request: URLRequest) async throws -> (Data, URLResponse) {
            let url = try XCTUnwrap(request.url)
            let path = url.path + (url.query.map { "?\($0)" } ?? "")
            lock.withLock { asked.append(path) }
            let page = pages[path]
            let response = try XCTUnwrap(HTTPURLResponse(
                url: url, statusCode: page == nil ? 404 : 200, httpVersion: nil, headerFields: nil
            ))
            return (Data((page ?? "").utf8), response)
        }
    }

    static func topicPage(_ topics: [(String, String)]) -> String {
        "<ul class='topic-list'>" + topics.enumerated().map { index, topic in
            "<li><a href='/baslik--\(index + 1)?a=popular'>\(topic.0)<small>\(topic.1)</small></a></li>"
        }.joined() + "</ul>"
    }
}
