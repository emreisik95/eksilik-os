import AppIntents

/// Opens a feed from a widget button. The system runs it inside the app, so it
/// belongs to both targets; the app says what opening means when it starts.
struct OpenFeedIntent: AppIntent {
    static var title: LocalizedStringResource = "Akışı aç"
    static var isDiscoverable = false
    static var openAppWhenRun = true

    @MainActor static var open: (URL) -> Void = { _ in }

    @Parameter(title: "Akış")
    var source: String

    init() {}

    init(source: String) {
        self.source = source
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        var components = URLComponents()
        components.scheme = "eksilik"
        components.host = "feed"
        components.queryItems = [URLQueryItem(name: "source", value: source)]
        if let url = components.url { Self.open(url) }
        return .result()
    }
}
