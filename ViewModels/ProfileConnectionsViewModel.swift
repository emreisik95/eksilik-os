import Foundation

@MainActor
final class ProfileConnectionsViewModel: ObservableObject {
    @Published var people: [ProfileConnection] = []
    @Published var isLoading = false
    @Published var error: String?

    let path: String
    let title: String
    private let userService: UserService
    private var lastPage = 0
    private(set) var hasMore = false
    /// Counts first-page loads, so a page requested before a refresh is not
    /// added to the list the refresh brought.
    private(set) var revision = 0
    private var revisionLoadingMore: Int?

    init(path: String, title: String, userService: UserService = UserService()) {
        self.userService = userService
        self.path = path
        self.title = title
    }

    func load(force: Bool = false) async {
        guard force || people.isEmpty, !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }

        do {
            let firstPage = try await userService.fetchProfileConnections(path: path)
            revision += 1
            people = firstPage
            lastPage = 1
            hasMore = !people.isEmpty
        } catch {
            self.error = error.localizedDescription
        }
    }

    func loadMore() async {
        let current = revision
        guard hasMore, !isLoading, revisionLoadingMore != current else { return }
        revisionLoadingMore = current
        error = nil
        defer { if revisionLoadingMore == current { revisionLoadingMore = nil } }

        do {
            let page = try await userService.fetchProfileConnections(path: path, page: lastPage + 1)
            guard current == revision else { return }
            let known = Set(people.map(\.id))
            let added = page.filter { !known.contains($0.id) }
            lastPage += 1
            // Only an empty or repeated page marks the end, so a changed page
            // size cannot cut the list short.
            hasMore = !added.isEmpty
            people += added
        } catch {
            guard current == revision else { return }
            self.error = error.localizedDescription
        }
    }
}
