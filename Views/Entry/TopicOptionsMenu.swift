import SwiftUI

struct TopicOptionsMenu: View {
    @ObservedObject var viewModel: EntryListViewModel
    let onDownload: () -> Void
    let onNavigate: @MainActor (Route) -> Void

    @State private var creatorNote: String?

    var body: some View {
        Menu {
            PageShareButtons(url: viewModel.shareURL, shareTitle: "başlığı paylaş")
            Divider()
            Button(action: onDownload) {
                Label("başlığı çevrimdışı indir", systemImage: "arrow.down.circle")
            }
            if viewModel.canLoadCreator {
                Button {
                    Task { await openTopicCreator() }
                } label: {
                    Label("başlığı açan", systemImage: "person.text.rectangle")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("başlık seçenekleri")
        .alert("başlığı açan", isPresented: Binding(
            get: { creatorNote != nil },
            set: { if !$0 { creatorNote = nil } }
        )) {
            Button("tamam", role: .cancel) {}
        } message: {
            Text(creatorNote ?? "")
        }
    }

    private func openTopicCreator() async {
        do {
            switch try await viewModel.loadTopicCreator() {
            case .author(let nick): onNavigate(.profile(username: nick))
            case .note(let note): creatorNote = note
            }
        } catch {
            creatorNote = error.localizedDescription
        }
    }
}
