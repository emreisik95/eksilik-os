import Foundation

/// A relation the signed-in user can hold with another author.
struct ProfileRelation: Equatable, Identifiable, Sendable {
    /// Raw values are the `r` codes the site uses.
    enum Kind: String, CaseIterable, Sendable {
        case follow = "b"
        case mute = "u"
        case blockTopics = "i"
        case block = "m"

        /// The element that carries this relation on a profile page.
        var elementID: String {
            switch self {
            case .follow: return "buddy-link"
            case .mute: return "button-mute-link"
            case .blockTopics: return "blocked-index-title-link"
            case .block: return "blocked-link"
            }
        }

        var listTitle: String {
            switch self {
            case .follow: return "takip edilenler"
            case .mute: return "sessize alınanlar"
            case .blockTopics: return "başlıkları engellenenler"
            case .block: return "engellenenler"
            }
        }

        var systemImage: String {
            switch self {
            case .follow: return "person.badge.plus"
            case .mute: return "speaker.slash"
            case .blockTopics: return "text.badge.xmark"
            case .block: return "hand.raised"
            }
        }

        var addTitle: String {
            switch self {
            case .follow: return "takip et"
            case .mute: return "sessize al"
            case .blockTopics: return "başlıklarını engelle"
            case .block: return "engelle"
            }
        }

        var removeTitle: String {
            switch self {
            case .follow: return "takibi bırak"
            case .mute: return "sessizden çıkar"
            case .blockTopics: return "başlıklarının engelini kaldır"
            case .block: return "engellemeyi bırak"
            }
        }
    }

    let kind: Kind
    let authorID: String
    var isActive: Bool

    var id: Kind { kind }
    var actionTitle: String { isActive ? kind.removeTitle : kind.addTitle }
}

/// The number the site answers an added relation with.
enum ProfileRelationOutcome {
    static func failureMessage(for response: String) -> String? {
        let code = Int(response.trimmingCharacters(in: CharacterSet(charactersIn: "\" \r\n\t")))
        switch code {
        case 0, 2: return nil // added, or it was there already
        case 1: return "yazar bulunamadı"
        case 3: return "daha fazla eklemeniz mümkün değil, sınırlardasınız."
        case 4: return "bunu yapmanız yakışıksız oldu"
        case 5: return "sistem kullanıcısı engellenemez"
        default: return "beklenmeyen bir hata oldu"
        }
    }
}

/// One author in the account's own followed, blocked or muted list.
struct RelatedAuthor: Identifiable, Equatable, Sendable {
    let id: String
    let nick: String
    let avatarURL: String?
}
