import XCTest
@testable import EksilikApp

final class WidgetBridgeTests: XCTestCase {
    private var suite = ""
    private var state: WidgetSharedState!
    private var folder: URL!

    override func setUpWithError() throws {
        suite = "WidgetBridgeTests.\(UUID().uuidString)"
        state = WidgetSharedState(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
    }

    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    func testWidgetsReloadOnlyWhenTheColorsChange() {
        var reloads = 0
        let bridge = WidgetBridge(state: state, reload: { reloads += 1 })
        bridge.share(AppTheme.light.palette)
        bridge.share(AppTheme.light.palette)
        XCTAssertEqual(reloads, 1)
        XCTAssertEqual(state.palette?.background, AppTheme.light.palette.background.hex)
        bridge.share(AppTheme.oled.palette)
        XCTAssertEqual(reloads, 2)
        XCTAssertEqual(state.palette?.accent, AppTheme.oled.palette.accent.hex)
    }

    private func topic(_ title: String) -> OfflineTopic {
        OfflineTopic(
            title: title, request: TopicRequest(link: "/\(title)--1"), contentMode: .normal,
            pageLimit: .fivePages, totalPages: 3
        )
    }

    func testReadingListHoldsReadableTopicsOnly() async throws {
        let store = OfflineTopicStore(rootURL: folder)
        var ready = topic("hazır")
        ready.completedPages = [1, 2]
        let waiting = topic("bekleyen")
        try await store.saveTopic(ready)
        try await store.saveTopic(waiting)
        var reloads = 0
        let bridge = WidgetBridge(state: state, reload: { reloads += 1 })
        await bridge.shareReadingList(from: store)
        XCTAssertEqual(state.readingList, [WidgetReadingItem(id: ready.id, title: "hazır", pageCount: 2)])
        try await store.deleteTopic(id: ready.id)
        await bridge.shareReadingList(from: store)
        XCTAssertTrue(state.readingList.isEmpty)
        XCTAssertEqual(reloads, 2)
    }
}
