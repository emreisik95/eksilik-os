import Foundation

@MainActor
final class ProfileConnectionsViewModel: ObservableObject {
    @Published var people: [ProfileConnection] = []
    @Published var isLoading = false
    @Published var error: String?

    let path: String
    let title: String
    private let userService: UserService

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
            people = try await userService.fetchProfileConnections(path: path)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
