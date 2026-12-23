import Foundation

/// The site's form for changing one's own entry, with the text as written.
struct EntryEditForm: Equatable, Sendable {
    let token: String
    let title: String
    let id: String
    let returnURL: String
    let startedAt: String
    let content: String
}

extension Notification.Name {
    /// Posted with the entry id as `object` once an edit is saved.
    static let entryEdited = Notification.Name("entryEdited")
}
