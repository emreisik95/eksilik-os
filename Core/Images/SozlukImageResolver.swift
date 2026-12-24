import Foundation

/// Finds the CDN file behind a `soz.lk` picture link and remembers it, since
/// every lookup costs a page load.
actor SozlukImageResolver {
    static let shared = SozlukImageResolver(cacheURL: defaultCacheURL)

    private static let cacheLimit = 2_000
    private static var defaultCacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sozluk-images.json")
    }

    private let client: HTTPClient
    private let cacheURL: URL
    private var inFlight: [String: Task<URL, Error>] = [:]
    private lazy var known: [String: URL] = loadCache()

    init(client: HTTPClient = .shared, cacheURL: URL) {
        self.client = client
        self.cacheURL = cacheURL
    }

    /// The address to download `url` from; any other link is its own.
    func downloadURL(for url: URL) async throws -> URL {
        guard let code = SozlukImageLink.code(in: url) else { return url }
        if let resolved = known[code] { return resolved }
        if let task = inFlight[code] { return try await task.value }

        let client = self.client
        let task = Task<URL, Error> {
            let html = try await client.fetchHTML(for: .imagePage(code: code))
            guard let resolved = SozlukImageLink.imageURL(inPage: html, code: code) else {
                throw ImagePipelineError.invalidResponse
            }
            return resolved
        }
        inFlight[code] = task
        defer { inFlight[code] = nil }

        let resolved = try await task.value
        remember(resolved, for: code)
        return resolved
    }

    /// Drops an address that no longer answers, so the next try looks it up again.
    func forget(_ url: URL) {
        guard let code = SozlukImageLink.code(in: url), known.removeValue(forKey: code) != nil else { return }
        saveCache()
    }

    private func remember(_ resolved: URL, for code: String) {
        if known.count >= Self.cacheLimit { known.removeAll() }
        known[code] = resolved
        saveCache()
    }

    private func loadCache() -> [String: URL] {
        guard let data = try? Data(contentsOf: cacheURL) else { return [:] }
        return (try? JSONDecoder().decode([String: URL].self, from: data)) ?? [:]
    }

    private func saveCache() {
        guard let data = try? JSONEncoder().encode(known) else { return }
        try? data.write(to: cacheURL, options: .atomic)
    }
}
