import XCTest
#if canImport(UIKit)
import UIKit
#endif
@testable import EksilikApp

extension OfflineDownloadManagerTests {
    func testBothBackgroundCallbacksWaitForTheMediaMoveAndRunOnlyOnceOnMain() async throws {
        let entered = expectation(description: "download reached the actual media move")
        let files = PausedMediaMove(entered: entered)
        defer { files.resumeMove() }
        let image = "https://images.example.invalid/\(UUID().uuidString).jpg"
        let harness = harness(fileManager: files) { _ in
            EntryPageParser.parse(html: DownloadFixture.page(number: 1, image: image, pages: 1), currentUsername: nil)
        }
        let transfer = Task {
            try await harness.manager.startDownload(
                title: "Arşiv", request: TopicRequest(link: "reader"), contentMode: .normal, pageLimit: .fivePages
            )
        }
        await fulfillment(of: [entered], timeout: 5)
        let destination = try XCTUnwrap(files.destination)
        let first = expectation(description: "first UIKit reconnect completed")
        let second = expectation(description: "second UIKit reconnect completed")
        let premature = expectation(description: "callback observed an unfinished file")
        premature.isInverted = true
        for delivered in [first, second] {
            delivered.assertForOverFulfill = true
            harness.manager.reconnect {
                XCTAssertTrue(Thread.isMainThread)
                let bytes = try? Data(contentsOf: destination)
                if bytes == nil { premature.fulfill() }
                XCTAssertEqual(bytes, Data([1, 2, 3]))
                delivered.fulfill()
            }
        }

        let session = try XCTUnwrap(harness.transport.session)
        harness.manager.urlSessionDidFinishEvents(forBackgroundURLSession: session)
        harness.manager.urlSessionDidFinishEvents(forBackgroundURLSession: session)
        await fulfillment(of: [premature], timeout: 0.2)
        files.resumeMove()
        await fulfillment(of: [first, second], timeout: 3)
        _ = try await transfer.value
    }

    #if canImport(UIKit)
    @MainActor
    func testAppDelegateImmediatelyCompletesAnUnrelatedBackgroundSession() {
        var callbacks = 0
        AppDelegate().application(UIApplication.shared, handleEventsForBackgroundURLSession: "other-session") {
            XCTAssertTrue(Thread.isMainThread)
            callbacks += 1
        }
        XCTAssertEqual(callbacks, 1)
    }
    #endif
}

private final class PausedMediaMove: FileManager, @unchecked Sendable {
    private let entered: XCTestExpectation
    private let release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var path: URL?
    var destination: URL? { lock.withLock { path } }

    init(entered: XCTestExpectation) { self.entered = entered }

    func resumeMove() { release.signal() }

    override func moveItem(at source: URL, to destination: URL) throws {
        if destination.deletingLastPathComponent().lastPathComponent == "media" {
            lock.withLock { path = destination }
            entered.fulfill()
            guard release.wait(timeout: .now() + 8) == .success else { throw URLError(.timedOut) }
        }
        try super.moveItem(at: source, to: destination)
    }
}
