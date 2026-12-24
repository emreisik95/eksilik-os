import SwiftUI

/// Topics with news from what the user follows. Opening the page is what turns
/// the site's light off, so the light is asked for again after each load.
struct EventsView: View {
    @EnvironmentObject private var session: SessionManager
    @EnvironmentObject private var deepLinkRouter: DeepLinkRouter
    @ObservedObject private var unread = UnreadMonitor.shared
    @StateObject private var viewModel = TopicListViewModel(listType: .events)

    var body: some View {
        TopicListContentView(viewModel: viewModel, emptyMessage: "yeni olay yok")
            .navigationTitle(L10n.Tab.events)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await unread.requestAlerts(!unread.alertsEnabled) }
                    } label: {
                        Image(systemName: unread.alertsEnabled ? "bell.fill" : "bell.slash")
                    }
                    .accessibilityLabel(unread.alertsEnabled ? "bildirimleri kapat" : "bildirimleri aç")
                    .accessibilityIdentifier("events.alerts")
                }
            }
            .task(id: hasNewsOnScreen) {
                guard hasNewsOnScreen, !viewModel.topics.isEmpty, !viewModel.isLoading else { return }
                await viewModel.loadTopics()
            }
            .onChange(of: viewModel.isLoading) { isLoading in
                guard !isLoading, viewModel.error == nil else { return }
                Task { await unread.refresh() }
            }
    }

    private var hasNewsOnScreen: Bool {
        deepLinkRouter.selectedMainTab == .events && session.hasUnreadEvents
    }
}

private struct UnreadPermissionAlert: ViewModifier {
    @ObservedObject var unread: UnreadMonitor
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.alert("bildirimlere izin verilmemiş", isPresented: $unread.needsSystemPermission) {
            Button("iOS ayarlarını aç") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("vazgeç", role: .cancel) {}
        } message: {
            Text("ek$ilik’in bildirim göndermesine iOS ayarlarından izin verebilirsin.")
        }
    }
}

extension View {
    func unreadPermissionAlert(_ unread: UnreadMonitor) -> some View {
        modifier(UnreadPermissionAlert(unread: unread))
    }
}
