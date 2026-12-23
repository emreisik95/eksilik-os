import Foundation

/// How rows are told apart in topic lists.
enum TopicListStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case standard
    case separated
    case striped
    case plain

    var id: String { rawValue }

    var name: String {
        switch self {
        case .standard: return "ek$ilik"
        case .separated: return "ince çizgili"
        case .striped: return "zebra"
        case .plain: return "çizgisiz"
        }
    }

    /// The other styles print the entry count as bare text.
    var showsCountInCapsule: Bool { self == .standard }
    var alternatesBackground: Bool { self == .standard || self == .striped }
    var showsSeparators: Bool { self == .standard || self == .separated }
}
