import Foundation

struct StatisticsSection: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let links: [Link]

    struct Link: Identifiable, Equatable, Sendable {
        var id: String { path }
        let title: String
        let path: String
    }
}

struct StatisticsPage: Equatable, Sendable {
    let heading: String
    let note: String?
    let rows: [Row]

    struct Row: Identifiable, Equatable, Sendable {
        /// Place in the list, which is also the ranking the page is about.
        let id: Int
        let title: String
        let value: String?
        let detail: String?
        let target: Target?
    }

    enum Target: Equatable, Sendable {
        case entry(id: String)
        case link(String)
    }
}
