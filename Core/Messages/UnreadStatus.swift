import Foundation

/// The lights in the site's own header. The page itself never carries them:
/// the site asks for them separately once a page has loaded.
struct UnreadStatus: Codable, Equatable, Sendable {
    var hasMessages = false
    var hasEvents = false

    enum CodingKeys: String, CodingKey {
        case hasMessages = "HasMessages"
        case hasEvents = "HasEvents"
    }

    enum Alert: String, CaseIterable, Sendable {
        case events
        case messages

        var title: String {
            switch self {
            case .events: return "olay var"
            case .messages: return "yeni mesajın var"
            }
        }

        var body: String {
            switch self {
            case .events: return "takip ettiklerinde yeni bir şeyler oldu"
            case .messages: return "mesaj kutunda okunmamış bir şey duruyor"
            }
        }

        /// Where tapping the notification leads, as one of the app's own links.
        var link: String { "eksilik://\(rawValue)" }
    }

    var active: Set<Alert> {
        var alerts: Set<Alert> = []
        if hasEvents { alerts.insert(.events) }
        if hasMessages { alerts.insert(.messages) }
        return alerts
    }

    /// Lights that came on since `previous`. One that stays on is not news again.
    func newAlerts(since previous: UnreadStatus) -> [Alert] {
        Alert.allCases.filter { active.contains($0) && !previous.active.contains($0) }
    }
}
