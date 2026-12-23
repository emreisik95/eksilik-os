import Combine
import Foundation

/// Where the reader is inside one topic listing.
struct ReadingPosition: Codable, Equatable, Sendable {
    var page: Int
    var savedAt: Date
}

struct ReadingRecord: Codable, Equatable, Sendable {
    var lastReadAt: Date
    /// Keyed by the listing's query ("" is the plain topic), because page 3 of
    /// "today's entries" has nothing to do with page 3 of the whole topic.
    var positions: [String: ReadingPosition]
}

/// Identifies a topic listing independently from the page that is open.
struct ReadingContext: Equatable, Sendable {
    let topicID: String
    let listing: String

    init?(request: TopicRequest) {
        guard let topicID = Self.topicID(inPath: request.path) else { return nil }
        self.topicID = topicID
        let base = request.settingPage(nil)
        listing = base.queryItems.isEmpty
            ? ""
            : String(base.pathAndQuery.dropFirst(base.path.count + 1))
    }

    static func topicID(link: String) -> String? {
        topicID(inPath: TopicRequest(link: link).path)
    }

    private static func topicID(inPath path: String) -> String? {
        guard let range = path.range(of: #"--\d+$"#, options: .regularExpression) else { return nil }
        return String(path[range].dropFirst(2))
    }
}

/// Remembers opened topics and pages on this device only. Nothing is sent
/// anywhere, and the whole history is removed on sign-out.
final class ReadingHistoryStore: ObservableObject {
    static let shared = ReadingHistoryStore()
    static let capacity = 1_000
    /// Filtered listings are rebuilt by the site every day.
    static let filteredPositionLifetime: TimeInterval = 24 * 60 * 60

    private static let storageKey = "readingHistoryV1"

    @Published private(set) var records: [String: ReadingRecord]

    private let defaults: UserDefaults
    private let now: () -> Date

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        records = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([String: ReadingRecord].self, from: $0) } ?? [:]
    }

    func isRead(link: String) -> Bool {
        guard let topicID = ReadingContext.topicID(link: link) else { return false }
        return records[topicID] != nil
    }

    func markRead(topicID: String) {
        var record = records[topicID] ?? ReadingRecord(lastReadAt: now(), positions: [:])
        record.lastReadAt = now()
        save(record, for: topicID)
    }

    func markUnread(link: String) {
        guard let topicID = ReadingContext.topicID(link: link), records[topicID] != nil else { return }
        records[topicID] = nil
        persist()
    }

    func recordPosition(page: Int, in context: ReadingContext) {
        var record = records[context.topicID] ?? ReadingRecord(lastReadAt: now(), positions: [:])
        record.lastReadAt = now()
        record.positions = record.positions.filter { isCurrent($0.value, listing: $0.key) }
        record.positions[context.listing] = ReadingPosition(page: max(1, page), savedAt: now())
        save(record, for: context.topicID)
    }

    /// The page worth offering to someone who just opened `currentPage`.
    func resumePage(in context: ReadingContext, currentPage: Int, totalPages: Int) -> Int? {
        guard let position = records[context.topicID]?.positions[context.listing],
              position.page > currentPage,
              position.page <= totalPages else { return nil }
        return isCurrent(position, listing: context.listing) ? position.page : nil
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
        if Thread.isMainThread {
            records = [:]
        } else {
            DispatchQueue.main.async { self.records = [:] }
        }
    }

    private func isCurrent(_ position: ReadingPosition, listing: String) -> Bool {
        listing.isEmpty
            || now().timeIntervalSince(position.savedAt) < Self.filteredPositionLifetime
    }

    private func save(_ record: ReadingRecord, for topicID: String) {
        var updated = records
        updated[topicID] = record
        if updated.count > Self.capacity {
            let expired = updated.sorted { $0.value.lastReadAt < $1.value.lastReadAt }
                .prefix(updated.count - Self.capacity)
            expired.forEach { updated[$0.key] = nil }
        }
        records = updated
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
