import Foundation

struct TopicService {
    private let client: HTTPClient

    init(client: HTTPClient = .shared) {
        self.client = client
    }

    func fetchPopularTopics(isBlocked: ((String) -> Bool)? = nil) async throws -> [Topic] {
        try await fetchPopularTopicsPaginated(page: 1, isBlocked: isBlocked).topics
    }

    func fetchTodayTopics(page: Int = 1, isBlocked: ((String) -> Bool)? = nil) async throws -> [Topic] {
        let html = try await client.fetchHTML(for: .today(page: page))
        await SessionManager.shared.updateFromHTML(html)
        return TopicListParser.parse(html: html, isBlocked: isBlocked)
    }

    func fetchFromEndpoint(_ endpoint: EksiEndpoint, isBlocked: ((String) -> Bool)? = nil) async throws -> [Topic] {
        let html = try await client.fetchHTML(for: endpoint)
        await SessionManager.shared.updateFromHTML(html)
        return TopicListParser.parse(html: html, isBlocked: isBlocked)
    }

    /// The search answers with full pages but no pager, so callers ask for
    /// the next page until one brings nothing new.
    func searchTopics(_ query: AdvancedSearchQuery, page: Int) async throws -> [Topic] {
        let html = try await client.fetchHTML(for: .advancedSearch(query, page: page))
        return TopicListParser.parse(html: html)
    }

    func fetchStatisticsIndex() async throws -> [StatisticsSection] {
        let html = try await client.fetchHTML(for: .statistics(path: nil))
        guard let sections = StatisticsParser.parseIndex(html: html) else {
            throw NetworkError.decodingFailed
        }
        return sections
    }

    func fetchStatistics(path: String) async throws -> StatisticsPage {
        let html = try await client.fetchHTML(for: .statistics(path: path))
        guard let page = StatisticsParser.parseList(html: html) else {
            throw NetworkError.decodingFailed
        }
        return page
    }

    func fetchPopularTopicsPaginated(
        page: Int, isBlocked: ((String) -> Bool)? = nil
    ) async throws -> (topics: [Topic], pagination: Pagination) {
        let endpoint: EksiEndpoint = page > 1 ? .popularPage(page: page) : .popular
        let html = try await client.fetchHTML(for: endpoint)
        await SessionManager.shared.updateFromHTML(html)
        let topics = TopicListParser.parse(html: html, isBlocked: isBlocked)
        let pagination = PaginationParser.parse(html: html)
        return (topics, pagination)
    }

    func fetchTodayTopicsPaginated(
        page: Int, isBlocked: ((String) -> Bool)? = nil
    ) async throws -> (topics: [Topic], pagination: Pagination) {
        let html = try await client.fetchHTML(for: .today(page: max(1, page)))
        await SessionManager.shared.updateFromHTML(html)
        return (
            TopicListParser.parse(html: html, isBlocked: isBlocked),
            PaginationParser.parse(html: html)
        )
    }

    func fetchFollowingTopicsPaginated(
        section: FollowingFeedSection,
        page: Int,
        isBlocked: ((String) -> Bool)? = nil
    ) async throws -> (topics: [Topic], pagination: Pagination) {
        let html = try await client.fetchHTML(for: section.endpoint(page: page))
        await SessionManager.shared.updateFromHTML(html)
        return (
            TopicListParser.parseActivityFeed(
                html: html,
                page: page,
                isBlocked: isBlocked
            ),
            PaginationParser.parse(html: html)
        )
    }
}
