import Combine
import Foundation

/// Reading behaviour preferences, kept apart from the visual ones in
/// `UserPreferences`.
final class ReadingExperienceStore: ObservableObject {
    static let shared = ReadingExperienceStore()

    @Published var swipes: EntrySwipeConfiguration { didSet { persistSwipes() } }
    @Published var continuousScrolling: Bool {
        didSet { defaults.set(continuousScrolling, forKey: Key.continuousScrolling) }
    }
    @Published var dimsReadTopics: Bool {
        didSet { defaults.set(dimsReadTopics, forKey: Key.dimsReadTopics) }
    }
    @Published var offersResume: Bool {
        didSet { defaults.set(offersResume, forKey: Key.offersResume) }
    }
    @Published var topicListStyle: TopicListStyle {
        didSet { defaults.set(topicListStyle.rawValue, forKey: Key.topicListStyle) }
    }
    /// The setup that was active before the last preset, so it can be undone.
    @Published var previousSetup: ExperienceSetup? { didSet { persistPreviousSetup() } }

    private enum Key {
        static let swipes = "entrySwipeConfiguration"
        static let continuousScrolling = "continuousEntryScrolling"
        static let dimsReadTopics = "dimsReadTopics"
        static let offersResume = "offersReadingResume"
        static let topicListStyle = "topicListStyle"
        static let previousSetup = "previousExperienceSetup"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        swipes = Self.decode(EntrySwipeConfiguration.self, key: Key.swipes, from: defaults) ?? .standard
        continuousScrolling = defaults.bool(forKey: Key.continuousScrolling)
        dimsReadTopics = defaults.object(forKey: Key.dimsReadTopics) == nil || defaults.bool(forKey: Key.dimsReadTopics)
        offersResume = defaults.object(forKey: Key.offersResume) == nil || defaults.bool(forKey: Key.offersResume)
        topicListStyle = defaults.string(forKey: Key.topicListStyle)
            .flatMap(TopicListStyle.init(rawValue:)) ?? .standard
        previousSetup = Self.decode(ExperienceSetup.self, key: Key.previousSetup, from: defaults)
    }

    private func persistSwipes() {
        guard let data = try? JSONEncoder().encode(swipes) else { return }
        defaults.set(data, forKey: Key.swipes)
    }

    private func persistPreviousSetup() {
        guard let previousSetup, let data = try? JSONEncoder().encode(previousSetup) else {
            defaults.removeObject(forKey: Key.previousSetup)
            return
        }
        defaults.set(data, forKey: Key.previousSetup)
    }

    private static func decode<Value: Decodable>(
        _ type: Value.Type,
        key: String,
        from defaults: UserDefaults
    ) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}
