import Foundation
import WidgetKit

@MainActor
final class TopicListViewModel: ObservableObject {
    @Published var topics: [Topic] = []
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var hasMore = false
    @Published var error: String?
    @Published var pagination: Pagination = .empty

    private let topicService: TopicService
    private let snapshotStore: WidgetSnapshotStore
    private let reloadWidget: () -> Void
    private var blockedStore: BlockedTopicStore?
    private var loadGeneration = UUID()

    enum ListType: String {
        case popular, today, todayInHistory, events
        case following, followingFavorites, latest, debe
        case eksiSeyler, kenar, caylaklar, cop, basiboslar
    }

    let listType: ListType
    private var currentPage = 1
    var year: Int?

    init(
        listType: ListType,
        topicService: TopicService = TopicService(),
        snapshotStore: WidgetSnapshotStore = .shared,
        reloadWidget: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() }
    ) {
        self.listType = listType
        self.topicService = topicService
        self.snapshotStore = snapshotStore
        self.reloadWidget = reloadWidget
    }

    func configure(blockedStore: BlockedTopicStore) {
        self.blockedStore = blockedStore
        let originalCount = topics.count
        topics.removeAll { blockedStore.isBlocked($0.title) }
        if topics.count != originalCount { persistWidgetSnapshotIfNeeded() }
    }

    func loadTopics() async {
        let generation = UUID()
        loadGeneration = generation
        isLoading = true
        isLoadingMore = false
        error = nil
        let filter: (String) -> Bool = { [weak blockedStore] title in
            blockedStore?.isBlocked(title) ?? false
        }

        do {
            let result = try await fetchPage(1, isBlocked: filter)
            guard loadGeneration == generation else { return }
            currentPage = 1
            topics = TopicPageMerger.merge(existing: [], incoming: result.topics)
            pagination = result.pagination
            hasMore = result.pagination.hasNextPage && !result.topics.isEmpty
            persistWidgetSnapshotIfNeeded()
        } catch {
            guard loadGeneration == generation else { return }
            self.error = error.localizedDescription
        }

        if loadGeneration == generation {
            isLoading = false
        }
    }

    func loadMore() async {
        guard hasMore, !isLoading, !isLoadingMore else { return }
        isLoadingMore = true
        let generation = loadGeneration
        error = nil
        defer {
            if loadGeneration == generation { isLoadingMore = false }
        }
        let nextPage = currentPage + 1

        let filter: (String) -> Bool = { [weak blockedStore] title in
            blockedStore?.isBlocked(title) ?? false
        }

        do {
            let result = try await fetchPage(nextPage, isBlocked: filter)
            guard loadGeneration == generation else { return }
            let merged = TopicPageMerger.merge(existing: topics, incoming: result.topics)
            let addedCount = merged.count - topics.count
            topics = merged
            currentPage = nextPage
            pagination = result.pagination
            hasMore = addedCount > 0 && result.pagination.hasNextPage
        } catch {
            guard loadGeneration == generation else { return }
            self.error = error.localizedDescription
        }
    }

    func blockTopic(_ title: String) {
        blockedStore?.block(title)
        let originalCount = topics.count
        topics.removeAll { blockedStore?.isBlocked($0.title) ?? ($0.title == title) }
        if topics.count != originalCount { persistWidgetSnapshotIfNeeded() }
    }

    // The enum switch intentionally keeps every supported home source explicit.
    // swiftlint:disable:next cyclomatic_complexity
    private func fetchPage(
        _ page: Int,
        isBlocked: @escaping (String) -> Bool
    ) async throws -> (topics: [Topic], pagination: Pagination) {
        switch listType {
        case .popular:
            return try await topicService.fetchPopularTopicsPaginated(page: page, isBlocked: isBlocked)
        case .today:
            return try await topicService.fetchTodayTopicsPaginated(page: page, isBlocked: isBlocked)
        case .todayInHistory:
            let topics = try await topicService.fetchFromEndpoint(.todayInHistory(year: year), isBlocked: isBlocked)
            return (topics, .empty)
        case .events:
            let topics = try await topicService.fetchFromEndpoint(.events, isBlocked: isBlocked)
            return (topics, .empty)
        case .following:
            return try await topicService.fetchFollowingTopicsPaginated(
                section: .written,
                page: page,
                isBlocked: isBlocked
            )
        case .followingFavorites:
            return try await topicService.fetchFollowingTopicsPaginated(
                section: .favorited,
                page: page,
                isBlocked: isBlocked
            )
        case .latest:
            let topics = try await topicService.fetchFromEndpoint(.latest, isBlocked: isBlocked)
            return (topics, .empty)
        case .debe:
            let topics = try await topicService.fetchFromEndpoint(.debe, isBlocked: isBlocked)
            return (topics, .empty)
        case .eksiSeyler:
            return ([], .empty)
        case .kenar:
            let topics = try await topicService.fetchFromEndpoint(.kenar, isBlocked: isBlocked)
            return (topics, .empty)
        case .caylaklar:
            let topics = try await topicService.fetchFromEndpoint(.caylaklar, isBlocked: isBlocked)
            return (topics, .empty)
        case .cop:
            let topics = try await topicService.fetchFromEndpoint(.cop, isBlocked: isBlocked)
            return (topics, .empty)
        case .basiboslar:
            let topics = try await topicService.fetchFromEndpoint(.basiboslar, isBlocked: isBlocked)
            return (topics, .empty)
        }
    }

    private func persistWidgetSnapshotIfNeeded() {
        let source: WidgetFeedSource
        switch listType {
        case .popular:
            source = .popular
        case .today:
            source = .today
        case .following:
            source = .following
        case .followingFavorites:
            return
        case .debe:
            source = .debe
        default:
            return
        }

        let items = topics.prefix(WidgetFeedParser.itemLimit).map { topic in
            WidgetFeedItem(
                title: topic.title,
                subtitle: source == .debe ? "debe" : nil,
                metadata: topic.entryCount.isEmpty ? nil : topic.entryCount,
                link: topic.link
            )
        }
        snapshotStore.save(
            WidgetFeedSnapshot(source: source, items: Array(items), updatedAt: Date())
        )
        reloadWidget()
    }
}
