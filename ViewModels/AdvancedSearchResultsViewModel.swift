import Foundation

@MainActor
final class AdvancedSearchResultsViewModel: ObservableObject {
    @Published private(set) var topics: [Topic] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasMore = true
    @Published private(set) var error: String?

    let query: AdvancedSearchQuery
    private let service: TopicService
    private var page = 0

    init(query: AdvancedSearchQuery, service: TopicService = TopicService()) {
        self.query = query
        self.service = service
    }

    func loadMore() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            let loaded = try await service.searchTopics(query, page: page + 1)
            let merged = TopicPageMerger.merge(existing: topics, incoming: loaded)
            hasMore = merged.count > topics.count
            topics = merged
            page += 1
        } catch {
            self.error = error.localizedDescription
        }
    }
}
