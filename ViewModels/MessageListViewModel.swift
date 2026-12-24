import Foundation

@MainActor
final class MessageListViewModel: ObservableObject {
    @Published var threads: [MessageThread] = []
    @Published var pagination: Pagination = .empty
    @Published var isLoading = false
    @Published var error: String?

    private let messageService: MessageService
    private var loadID = UUID()

    init(messageService: MessageService = MessageService()) {
        self.messageService = messageService
    }

    func loadMessages(page: Int? = nil) async {
        let request = UUID()
        loadID = request
        isLoading = true
        error = nil

        do {
            let result = try await messageService.fetchMessages(page: page)
            guard loadID == request else { return }
            threads = result.threads
            pagination = result.pagination
        } catch {
            guard loadID == request else { return }
            self.error = error.localizedDescription
        }

        isLoading = false
    }

    func goToPage(_ page: Int) async {
        await loadMessages(page: page)
    }
}
