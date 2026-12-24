import Foundation

@MainActor
final class RelationListViewModel: ObservableObject {
    @Published private(set) var kind: ProfileRelation.Kind = .follow
    @Published private(set) var authors: [RelatedAuthor] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasMore = true
    @Published private(set) var loadError: String?
    @Published private(set) var removing: Set<String> = []
    @Published var actionError: String?

    private let service: UserService
    private var page = 0
    private var generation = UUID()

    init(service: UserService = UserService()) {
        self.service = service
    }

    func select(_ kind: ProfileRelation.Kind) async {
        guard self.kind != kind else { return }
        self.kind = kind
        authors = []
        await reload()
    }

    func reload() async {
        generation = UUID()
        page = 0
        hasMore = true
        isLoading = false
        await loadMore()
    }

    func loadMore() async {
        guard hasMore, !isLoading else { return }
        let generation = generation
        let next = page + 1
        isLoading = true
        loadError = nil
        do {
            let loaded = try await service.fetchRelatedAuthors(kind, page: next)
            guard self.generation == generation else { return }
            let existing = next == 1 ? [] : authors
            let known = Set(existing.map(\.id))
            let fresh = loaded.filter { !known.contains($0.id) }
            authors = existing + fresh
            page = next
            hasMore = !fresh.isEmpty
        } catch {
            guard self.generation == generation else { return }
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    func remove(_ author: RelatedAuthor) async {
        guard removing.insert(author.id).inserted else { return }
        defer { removing.remove(author.id) }
        let kind = kind
        do {
            try await service.setRelation(kind, authorID: author.id, isActive: false)
            if self.kind == kind { authors.removeAll { $0.id == author.id } }
        } catch {
            actionError = error.localizedDescription
        }
    }
}
