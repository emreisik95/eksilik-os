import Foundation

@MainActor
final class MessageThreadViewModel: ObservableObject {
    @Published var messages: [Message] = []
    @Published var isLoading = false
    @Published var error: String?

    private let messageService: MessageService
    private var loadID = UUID()
    let threadLink: String
    let threadTitle: String

    init(link: String, title: String, messageService: MessageService = MessageService()) {
        self.messageService = messageService
        self.threadLink = link
        self.threadTitle = title
    }

    func loadMessages() async {
        let request = UUID()
        loadID = request
        isLoading = true
        error = nil

        do {
            let result = try await messageService.fetchThread(id: threadLink, participant: threadTitle)
            guard loadID == request else { return }
            messages = result
        } catch {
            guard loadID == request else { return }
            self.error = error.localizedDescription
        }

        isLoading = false
    }
}
