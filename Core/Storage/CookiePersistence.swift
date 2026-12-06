import Foundation
import WebKit

struct CookiePersistence {
    static var shared: Self { Self(siteURL: URL(string: EksiRouter.baseURL)) }
    private let siteURL: URL?
    private let storage: HTTPCookieStorage
    private let defaults: UserDefaults
    private let key: String

    init(
        siteURL: URL?, storage: HTTPCookieStorage = .shared,
        defaults: UserDefaults = .standard, key: String = "persistedCookies_v2"
    ) {
        self.siteURL = siteURL
        self.storage = storage
        self.defaults = defaults
        self.key = key
    }

    private func persist(_ cookies: [HTTPCookie]) {
        let dicts: [[String: String]] = cookies.map { cookie in
            var dict: [String: String] = [
                "name": cookie.name,
                "value": cookie.value,
                "domain": cookie.domain,
                "path": cookie.path,
            ]
            if let expires = cookie.expiresDate {
                dict["expires"] = ISO8601DateFormatter().string(from: expires)
            }
            if cookie.isSecure { dict["secure"] = "1" }
            if cookie.isHTTPOnly { dict["httpOnly"] = "1" }
            return dict
        }

        let previous = persistedData().flatMap { try? JSONDecoder().decode([[String: String]].self, from: $0) } ?? []
        let otherSites = previous.filter { !belongsToSite(domain: $0["domain"] ?? ".eksisozluk.com") }
        let records = otherSites + dicts
        guard !records.isEmpty else {
            KeychainHelper.delete(key: key)
            defaults.removeObject(forKey: key)
            return
        }
        if let data = try? JSONEncoder().encode(records),
           KeychainHelper.save(key: key, value: data.base64EncodedString()) {
            defaults.removeObject(forKey: key)
            print("🍪 Saved \(dicts.count) cookies")
        }
    }

    /// Restore cookies from Keychain to HTTPCookieStorage, migrating legacy defaults once.
    func restore() {
        guard let data = persistedData(),
              let dicts = try? JSONDecoder().decode([[String: String]].self, from: data) else { return }

        var count = 0
        for dict in dicts {
            var props: [HTTPCookiePropertyKey: Any] = [
                .name: dict["name"] ?? "",
                .value: dict["value"] ?? "",
                .domain: dict["domain"] ?? ".eksisozluk.com",
                .path: dict["path"] ?? "/",
            ]
            if let expiresStr = dict["expires"],
               let date = ISO8601DateFormatter().date(from: expiresStr) {
                props[.expires] = date
            }
            if dict["secure"] == "1" { props[.secure] = "TRUE" }
            if dict["httpOnly"] == "1" { props[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }

            if let cookie = HTTPCookie(properties: props), shouldMirror(cookie) {
                storage.setCookie(cookie)
                count += 1
            }
        }
        print("🍪 Restored \(count) cookies")
    }

    func clear() {
        persist([])
        (storage.cookies ?? [])
            .filter(belongsToSite)
            .forEach(storage.deleteCookie)
    }

    @MainActor
    func clearWebViewCookies(in dataStore: WKWebsiteDataStore? = nil) async {
        let store = (dataStore ?? .default()).httpCookieStore
        let cookies = await store.allCookies()
        for cookie in cookies where belongsToSite(cookie) {
            await store.deleteCookie(cookie)
        }
    }

    /// Check if we have persisted auth cookies
    var hasAuthCookies: Bool {
        guard let siteURL,
              let cookies = storage.cookies(for: siteURL) else { return false }
        // eksisozluk uses these cookies for auth
        return cookies.contains(where: { $0.name == ".AspNetCore.Cookies" || $0.name == "a" })
    }

    /// Sync cookies from WKWebView to HTTPCookieStorage and persist
    @MainActor
    func syncFromWebView(in dataStore: WKWebsiteDataStore? = nil) async {
        let cookies = await (dataStore ?? .default()).httpCookieStore.allCookies()
        saveBrowserCookies(cookies)
    }

    func saveBrowserCookies(_ cookies: [HTTPCookie]) {
        guard siteURL?.host != nil else { return }
        let now = Date()
        let snapshot = cookies.filter { shouldMirror($0) && ($0.expiresDate.map { $0 > now } ?? true) }
        let current = Set(snapshot.map(Identifier.init))
        for previous in storage.cookies ?? [] where shouldMirror(previous) && !current.contains(Identifier(previous)) {
            storage.deleteCookie(previous)
        }
        snapshot.forEach(storage.setCookie)
        persist(snapshot)
    }

    /// Inject cookies from HTTPCookieStorage into WKWebView and wait for completion
    @MainActor
    func injectIntoWebView(in dataStore: WKWebsiteDataStore? = nil) async {
        let store = (dataStore ?? .default()).httpCookieStore
        for cookie in storage.cookies ?? [] where shouldMirror(cookie) {
            await store.setCookie(cookie)
        }
    }

    func shouldMirror(_ cookie: HTTPCookie) -> Bool {
        // Cloudflare manages clearance in the browser that completed verification.
        belongsToSite(cookie) && cookie.name != "cf_clearance"
    }

    private func persistedData() -> Data? {
        if let encoded = KeychainHelper.get(key: key),
           let data = Data(base64Encoded: encoded) {
            return data
        }

        guard let legacyData = defaults.data(forKey: key) else { return nil }
        if KeychainHelper.save(key: key, value: legacyData.base64EncodedString()) {
            defaults.removeObject(forKey: key)
        }
        return legacyData
    }

    private struct Identifier: Hashable {
        let name: String
        let domain: String
        let path: String

        init(_ cookie: HTTPCookie) {
            name = cookie.name
            domain = cookie.domain.lowercased()
            path = cookie.path
        }
    }

    private func belongsToSite(_ cookie: HTTPCookie) -> Bool { belongsToSite(domain: cookie.domain) }

    private func belongsToSite(domain: String) -> Bool {
        guard let host = siteURL?.host?.lowercased(), !host.isEmpty else { return false }
        let root = host.hasSuffix(".eksisozluk.com") ? "eksisozluk.com" : host
        let domain = domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return domain == root || domain.hasSuffix("." + root)
    }
}
