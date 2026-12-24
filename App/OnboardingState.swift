import Combine
import Foundation

/// Whether the first-launch questions still have to be answered. People who
/// update from an earlier version already have their setup and are never asked.
final class OnboardingState: ObservableObject {
    static let shared = OnboardingState()

    @Published private(set) var isPending: Bool

    private enum Stored: String {
        case pending
        case done
    }

    private static let key = "onboardingState"
    /// Written by the system, so they say nothing about an earlier version.
    private static let systemKeyPrefixes = ["Apple", "NS", "com.apple", "WebKit", "AK", "PK", "INNext"]

    private let defaults: UserDefaults

    /// Has to be created before anything else stores a preference: the first
    /// launch is recognised by the app having no preferences at all.
    init(defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) {
        self.defaults = defaults
        if let stored = defaults.string(forKey: Self.key) {
            isPending = stored == Stored.pending.rawValue
            return
        }
        let saved = domain.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
        let isFirstLaunch = saved.keys.allSatisfy { key in
            Self.systemKeyPrefixes.contains { key.hasPrefix($0) }
        }
        isPending = isFirstLaunch
        // Stored right away so that closing the app half-way asks again.
        defaults.set((isFirstLaunch ? Stored.pending : .done).rawValue, forKey: Self.key)
    }

    func finish() {
        defaults.set(Stored.done.rawValue, forKey: Self.key)
        isPending = false
    }
}
