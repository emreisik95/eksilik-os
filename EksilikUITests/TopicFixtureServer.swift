import Network
import XCTest

final class TopicFixtureServer {
    private let slug = "arsiv-" + UUID().uuidString.lowercased()
    var title: String { "arşiv 1 " + slug.suffix(8) }
    private var path: String { "/" + slug + "--1234" }
    struct Reply {
        let status: String
        let contentType: String
        let body: Data

        static func html(_ fragment: String, status: String = "200 OK") -> Reply {
            let body = "<html><head><meta charset='utf-8'><title>fixture</title></head><body>"
                + fragment + "</body></html>"
            return Reply(status: status, contentType: "text/html; charset=utf-8", body: Data(body.utf8))
        }
    }

    private let extraRoute: ((String, URLComponents) -> Reply?)?
    private let pages: Int
    let submitted = XCTestExpectation(description: "local editor POST")
    private let listener: NWListener
    private let queue = DispatchQueue(label: "eksilik.ui-test.fixture")

    init(pages: Int = 1, extraRoute: ((String, URLComponents) -> Reply?)? = nil) throws {
        self.extraRoute = extraRoute
        self.pages = pages
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
    }

    func start() throws -> String {
        let ready = XCTestExpectation(description: "loopback server ready")
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.fulfill() }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.start(queue: self.queue)
            self.read(connection, buffer: Data())
        }
        listener.start(queue: queue)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        return "http://127.0.0.1:" + String(try XCTUnwrap(listener.port).rawValue)
    }

    func stop() {
        listener.cancel()
    }

    private func read(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, done, error in
            let buffer = buffer + (data ?? Data())
            if buffer.range(of: Data("\r\n\r\n".utf8)) != nil {
                let request = String(data: buffer, encoding: .utf8) ?? ""
                let start = request.split(separator: " ", maxSplits: 2)
                guard start.count >= 2, let route = URLComponents(string: String(start[1])) else {
                    connection.cancel()
                    return
                }
                var reply = self.reply(to: route, method: String(start[0]))
                // Asked for as AJAX, the site sends these without the page around them.
                if route.path.hasPrefix("/istatistik"), request.lowercased().contains("x-requested-with:") {
                    reply = .html("<h3>yazarlar</h3><ul class='index-list'></ul>")
                }
                let headers = "HTTP/1.1 \(reply.status)\r\nContent-Type: \(reply.contentType)\r\n"
                    + "Cache-Control: no-store\r\nContent-Length: \(reply.body.count)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(headers.utf8) + reply.body, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            } else if done || error != nil || buffer.count >= 16384 {
                connection.cancel()
            } else {
                self.read(connection, buffer: buffer)
            }
        }
    }

    private func reply(to route: URLComponents, method: String) -> Reply {
        if let reply = extraRoute?(method, route) { return reply }
        let pageNumber = route.queryItems?.first(where: { $0.name == "p" })?.value.flatMap { Int($0) } ?? 1
        let (status, fragment) = page(path: route.path, number: pageNumber, isPost: method == "POST")
        return .html(fragment, status: status)
    }

    private func page(path: String, number: Int, isPost: Bool) -> (String, String) {
        switch path {
        case "/": return ("200 OK", "<main>Ekşi Sözlük</main>")
        case "/basliklar/gundem":
            let item = "<li><a href='\(self.path)'>\(title)<small>1</small></a></li>"
            return ("200 OK", "<ul class='topic-list partial mobile'>\(item)</ul>")
        case "/entry/ekle" where isPost:
            submitted.fulfill()
            return ("200 OK", "kaydedildi")
        case self.path:
            return ("200 OK", """
                <h1 id="title" data-title="\(title)" data-slug="\(slug)" data-id="1234"></h1>
                <ul id="entry-item-list"><li data-author="deneme yazarı" data-author-id="5">
                <div class="content">Çevrimdışı okunabilen deneme metni.</div>
                <a class="entry-date permalink" href="/entry/4321">01.01.2026</a></li></ul>
                <div class="pager" data-currentpage="\(number)" data-pagecount="\(pages)"></div>
                <form><input name="__RequestVerificationToken" value="local">
                <input name="Title" value="\(title)"><input name="Id" value="1234">
                <input name="ReturnUrl" value="\(self.path)"></form>
                """)
        default: return ("404 Not Found", "missing")
        }
    }
}
