import Foundation
import WidgetKit

/// Parsed pages kept in the extension's own cache folder, so a tap on a widget
/// button does not have to wait for the network.
struct WidgetCache {
    static let shared = WidgetCache(
        folder: (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("widget-pages", isDirectory: true)
    )
    static let lifetime: TimeInterval = 3 * 24 * 60 * 60

    struct Record<Value: Codable>: Codable {
        let value: Value
        let savedAt: Date
    }

    let folder: URL

    func save<Value: Codable>(_ value: Value, for key: String, at date: Date) {
        guard let data = try? JSONEncoder().encode(Record(value: value, savedAt: date)) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = file(for: key)
        try? data.write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
        removeFiles(olderThan: date.addingTimeInterval(-Self.lifetime))
    }

    func load<Value: Codable>(_ type: Value.Type, for key: String) -> Record<Value>? {
        guard let data = try? Data(contentsOf: file(for: key)) else { return nil }
        return try? JSONDecoder().decode(Record<Value>.self, from: data)
    }

    private func file(for key: String) -> URL {
        let name = key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? key
        return folder.appendingPathComponent(name).appendingPathExtension("json")
    }

    private func removeFiles(olderThan date: Date) {
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey]
        )
        for file in files ?? [] {
            let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
            if let modified, modified < date { try? FileManager.default.removeItem(at: file) }
        }
    }
}

/// What people picked with the widget's own buttons: a row, a tab, a year.
struct WidgetChoices {
    static let shared = WidgetChoices(
        defaults: UserDefaults(suiteName: WidgetSnapshotStore.appGroupID) ?? .standard
    )

    let defaults: UserDefaults
    var now: () -> Date = Date.init

    /// `lifetime` lets a list return to its start some time after the last tap.
    func value(_ slot: String, lifetime: TimeInterval? = nil) -> Int? {
        guard let stored = defaults.dictionary(forKey: valueKey(slot)),
              let value = stored["value"] as? Int, let date = stored["date"] as? Date else { return nil }
        if let lifetime, now().timeIntervalSince(date) >= lifetime { return nil }
        return value
    }

    func set(_ value: Int, for slot: String) {
        defaults.set(["value": value, "date": now()] as [String: Any], forKey: valueKey(slot))
    }

    /// The next timeline of `slot` skips the cache and starts from the top.
    func requestRefresh(_ slot: String) {
        defaults.removeObject(forKey: valueKey(slot))
        defaults.set(true, forKey: refreshKey(slot))
    }

    func takeRefreshRequest(_ slot: String) -> Bool {
        defer { defaults.removeObject(forKey: refreshKey(slot)) }
        return defaults.bool(forKey: refreshKey(slot))
    }

    private func valueKey(_ slot: String) -> String { "widget.choice.\(slot)" }
    private func refreshKey(_ slot: String) -> String { "widget.refresh.\(slot)" }
}

struct WidgetServices {
    /// Taps inside this window reuse what is already on the device.
    static let freshness: TimeInterval = 15 * 60
    static let refreshInterval: TimeInterval = 30 * 60
    /// A paged list goes back to its first row this long after the last tap.
    static let positionLifetime: TimeInterval = 60 * 60

    var snapshots = WidgetSnapshotStore.shared
    var cache = WidgetCache.shared
    var choices = WidgetChoices.shared
    var shared = WidgetSharedState.shared
    var now: () -> Date = Date.init
    var load: (URLRequest) async throws -> (Data, URLResponse) = { request in
        try await URLSession.shared.data(for: request)
    }

    static func slot(_ name: String, _ family: WidgetFamily) -> String { "\(name).\(family.rawValue)" }

    func offset(_ slot: String, count: Int) -> Int {
        let offset = choices.value(slot, lifetime: Self.positionLifetime) ?? 0
        return (0..<count).contains(offset) ? offset : 0
    }

    // MARK: - Pages

    func html(path: String) async -> String? {
        guard let url = URL(string: "https://eksisozluk.com\(path)") else { return nil }
        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)",
            forHTTPHeaderField: "User-Agent"
        )
        request.timeoutInterval = 10
        guard let (data, response) = try? await load(request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Feeds shared with the app. "takip" only ever comes from the app.
    func feed(_ source: WidgetFeedSource, refreshing: Bool = false) async -> WidgetFeedSnapshot? {
        let saved = snapshots.load(source: source)
        guard let path = Self.path(of: source) else { return saved }
        if !refreshing, let saved, !saved.items.isEmpty, isFresh(saved.updatedAt) { return saved }

        guard let html = await html(path: path) else { return saved }
        let items = source == .debe
            ? WidgetFeedParser.parseDebe(html: html)
            : WidgetFeedParser.parseTopics(html: html)
        guard !items.isEmpty else { return saved }
        let snapshot = WidgetFeedSnapshot(source: source, items: items, updatedAt: now())
        snapshots.save(snapshot)
        return snapshot
    }

    /// Other public lists, cached only for the widgets.
    func topics(
        path: String, key: String, freshness: TimeInterval = Self.freshness, refreshing: Bool = false,
        parse: (String) -> [WidgetFeedItem] = WidgetFeedParser.parseTopics
    ) async -> [WidgetFeedItem] {
        let saved = cache.load([WidgetFeedItem].self, for: key)
        if !refreshing, let saved, now().timeIntervalSince(saved.savedAt) < freshness { return saved.value }
        guard let html = await html(path: path) else { return saved?.value ?? [] }
        let items = parse(html)
        guard !items.isEmpty else { return saved?.value ?? [] }
        cache.save(items, for: key, at: now())
        return items
    }

    func entry(link: String) async -> WidgetEntryText? {
        let key = "entry\(link)"
        if let saved = cache.load(WidgetEntryText.self, for: key) { return saved.value }
        guard let html = await html(path: link), let entry = WidgetFeedParser.parseEntry(html: html) else { return nil }
        cache.save(entry, for: key, at: now())
        return entry
    }

    private func isFresh(_ date: Date) -> Bool {
        abs(now().timeIntervalSince(date)) < Self.freshness
    }

    private static func path(of source: WidgetFeedSource) -> String? {
        switch source {
        case .popular: return "/basliklar/gundem"
        case .today: return "/basliklar/bugun/1"
        case .debe: return "/debe"
        case .following, .user: return nil
        }
    }
}
