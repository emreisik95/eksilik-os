import Foundation

@MainActor
final class MessageThreadViewModel: ObservableObject {
    @Published private var conversation = MessageConversation(messages: [], olderThreadID: nil)
    @Published var isLoading = false
    @Published var error: String?
    @Published private(set) var isLoadingOlder = false
    @Published private(set) var olderError: String?

    var messages: [Message] { conversation.messages }
    var participantAvatarURL: String? { conversation.participantAvatarURL }
    var hasOlderMessages: Bool { conversation.olderThreadID != nil }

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
            conversation = result
            olderError = nil
        } catch {
            guard loadID == request else { return }
            self.error = error.localizedDescription
        }

        isLoading = false
    }

    func loadOlderMessages() async {
        guard hasOlderMessages, !isLoadingOlder, !isLoading else { return }
        let request = loadID
        isLoadingOlder = true
        olderError = nil
        defer { isLoadingOlder = false }

        do {
            let result = try await messageService.fetchOlderMessages(before: conversation, participant: threadTitle)
            // A reload in the meantime replaced the conversation this extends.
            guard loadID == request else { return }
            conversation = result
        } catch {
            guard loadID == request else { return }
            olderError = error.localizedDescription
        }
    }
}
