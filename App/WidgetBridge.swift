import SwiftUI
import WidgetKit

/// Hands the widgets what only the app knows: its colors and the saved topics.
struct WidgetBridge {
    var state = WidgetSharedState.shared
    var reload: () -> Void = { WidgetCenter.shared.reloadAllTimelines() }

    func share(_ palette: ThemePalette) {
        let colors = WidgetPalette(
            background: palette.background.hex, text: palette.label.hex, accent: palette.accent.hex
        )
        if state.save(colors) { reload() }
    }

    func shareReadingList(from store: OfflineTopicStore = .shared) async {
        guard let topics = try? await store.listTopics() else { return }
        let items = topics.filter(\.isReadable).map {
            WidgetReadingItem(id: $0.id, title: $0.title, pageCount: $0.completedPages.count)
        }
        if state.replaceReadingList(with: items) { reload() }
    }
}

private struct WidgetBridgeModifier: ViewModifier {
    let palette: ThemePalette
    private let bridge = WidgetBridge()

    func body(content: Content) -> some View {
        content
            .onAppear { bridge.share(palette) }
            .onChange(of: palette, perform: bridge.share)
            .task { await bridge.shareReadingList() }
            // A download posts after every page; one update at the end is enough.
            .onReceive(
                NotificationCenter.default.publisher(for: .offlineTopicsDidChange)
                    .debounce(for: .seconds(1), scheduler: RunLoop.main)
            ) { _ in
                Task { await bridge.shareReadingList() }
            }
    }
}

extension View {
    func sharingWithWidgets(_ palette: ThemePalette) -> some View {
        modifier(WidgetBridgeModifier(palette: palette))
    }
}
