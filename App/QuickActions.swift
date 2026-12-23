import UIKit

/// Home-screen quick actions, expressed as the deep links the app already has.
enum QuickAction: String, CaseIterable {
    case gundem
    case bugun
    case debe
    case takip

    var title: String {
        switch self {
        case .gundem: return "gündem"
        case .bugun: return "bugün"
        case .debe: return "debe"
        case .takip: return "takip"
        }
    }

    var systemImage: String {
        switch self {
        case .gundem: return "flame"
        case .bugun: return "sun.max"
        case .debe: return "crown"
        case .takip: return "bell"
        }
    }

    var url: URL? { URL(string: "eksilik://feed?source=\(rawValue)") }

    private static let typePrefix = "eksilik.feed."

    init?(shortcutType: String) {
        guard shortcutType.hasPrefix(Self.typePrefix) else { return nil }
        self.init(rawValue: String(shortcutType.dropFirst(Self.typePrefix.count)))
    }

    var shortcutItem: UIApplicationShortcutItem {
        UIApplicationShortcutItem(
            type: Self.typePrefix + rawValue,
            localizedTitle: title,
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: systemImage)
        )
    }
}

@MainActor
final class QuickActionCenter: ObservableObject {
    static let shared = QuickActionCenter()

    @Published private(set) var pendingURL: URL?

    @discardableResult
    func receive(shortcutType: String) -> Bool {
        guard let url = QuickAction(shortcutType: shortcutType)?.url else { return false }
        pendingURL = url
        return true
    }

    /// Leaves the link for the root view, which may not exist yet on a cold start.
    func receive(url: URL) {
        pendingURL = url
    }

    func consume() -> URL? {
        // Observers consume on every change, so writing nil over nil would
        // notify them again forever.
        guard let url = pendingURL else { return nil }
        pendingURL = nil
        return url
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let item = connectionOptions.shortcutItem else { return }
        QuickActionCenter.shared.receive(shortcutType: item.type)
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(QuickActionCenter.shared.receive(shortcutType: shortcutItem.type))
    }
}
