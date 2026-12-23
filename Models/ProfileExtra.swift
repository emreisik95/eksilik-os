import Foundation

/// Profile lists the site keeps on pages of their own.
enum ProfileExtraKind: String, CaseIterable, Hashable, Identifiable, Sendable {
    case favoriteAuthors = "favori-yazarlari"
    case channels = "katkida-bulundugu-kanallar"
    case requests = "ukteleri"
    case references = "referanslar"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .favoriteAuthors: return "favori yazarları"
        case .channels: return "katkıda bulunduğu kanallar"
        case .requests: return "ukteleri"
        case .references: return "referanslar"
        }
    }

    var systemImage: String {
        switch self {
        case .favoriteAuthors: return "heart.text.square"
        case .channels: return "number"
        case .requests: return "lightbulb"
        case .references: return "person.line.dotted.person"
        }
    }
}

struct ProfileExtraItem: Identifiable, Equatable, Sendable {
    enum Target: Equatable, Sendable {
        case author(String)
        case topicList(link: String)
        case topic(link: String)
    }

    let id: Int
    let title: String
    let detail: String?
    let target: Target
}

/// Who opened a topic, or the site's note when it names nobody.
enum TopicCreator: Equatable, Sendable {
    case author(String)
    case note(String)
}
