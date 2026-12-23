import Foundation

/// The app's current colors, for widgets that follow the app theme.
struct WidgetPalette: Codable, Equatable, Sendable {
    let background: UInt32
    let text: UInt32
    let accent: UInt32
}

/// A topic saved for offline reading, as the reading list widget shows it.
struct WidgetReadingItem: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let pageCount: Int
    var isRead = false
}

/// What the app hands over to its widgets, and the marks people leave there.
struct WidgetSharedState {
    static let shared = WidgetSharedState(
        defaults: UserDefaults(suiteName: WidgetSnapshotStore.appGroupID) ?? .standard
    )

    private static let paletteKey = "widget.palette"
    private static let readingListKey = "widget.readingList"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var palette: WidgetPalette? { value(for: Self.paletteKey) }

    /// Returns whether the colors changed.
    @discardableResult
    func save(_ palette: WidgetPalette) -> Bool {
        guard palette != self.palette else { return false }
        set(palette, for: Self.paletteKey)
        return true
    }

    var readingList: [WidgetReadingItem] { value(for: Self.readingListKey) ?? [] }

    /// Replaces the list but keeps the marks of topics that are still in it.
    /// Returns whether anything changed.
    @discardableResult
    func replaceReadingList(with items: [WidgetReadingItem]) -> Bool {
        let current = readingList
        let read = Set(current.filter(\.isRead).map(\.id))
        let updated = items.map { item in
            var item = item
            item.isRead = item.isRead || read.contains(item.id)
            return item
        }
        guard updated != current else { return false }
        set(updated, for: Self.readingListKey)
        return true
    }

    func setRead(_ isRead: Bool, id: String) {
        var items = readingList
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isRead = isRead
        set(items, for: Self.readingListKey)
    }

    private func value<Value: Decodable>(for key: String) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func set(_ value: some Encodable, for key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}
