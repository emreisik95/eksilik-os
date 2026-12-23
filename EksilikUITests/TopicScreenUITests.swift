import UIKit
import XCTest

/// Gestures on a topic page: moving between an entry's images, and pulling to refresh.
@MainActor
final class TopicScreenUITests: XCTestCase {
    func testSwipingMovesBetweenTheImagesOfAnEntry() throws {
        let app = try openTopic()
        let first = app.buttons["görsel 1"]
        XCTAssertTrue(first.waitForExistence(timeout: 15), app.debugDescription)
        first.tap()
        XCTAssertTrue(app.staticTexts["1 / 3"].waitForExistence(timeout: 8))
        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["2 / 3"].waitForExistence(timeout: 5))
        keepScreenshot(of: app, named: "gallery-second")
        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["3 / 3"].waitForExistence(timeout: 5))
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["2 / 3"].waitForExistence(timeout: 5))

        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.doubleTap()
        keepScreenshot(of: app, named: "gallery-zoomed")
        app.swipeLeft()
        XCTAssertFalse(app.staticTexts["3 / 3"].waitForExistence(timeout: 2), "A zoomed image is moved, not left")
        middle.doubleTap()
        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["3 / 3"].waitForExistence(timeout: 5))
    }

    func testPullingAnImageDownClosesTheGallery() throws {
        let app = try openTopic()
        let first = app.buttons["görsel 1"]
        XCTAssertTrue(first.waitForExistence(timeout: 15), app.debugDescription)
        first.tap()
        let counter = app.staticTexts["1 / 3"]
        XCTAssertTrue(counter.waitForExistence(timeout: 8))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))

        let nearby = middle.withOffset(CGVector(dx: 0, dy: 60))
        middle.press(forDuration: 0.05, thenDragTo: nearby, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertFalse(counter.waitForNonExistence(timeout: 2), "A short pull goes back")

        middle.doubleTap()
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 260)))
        XCTAssertFalse(counter.waitForNonExistence(timeout: 2), "A zoomed image is moved, not closed")
        middle.doubleTap()

        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 300)))
        XCTAssertTrue(counter.waitForNonExistence(timeout: 5))
        XCTAssertTrue(first.isHittable, "The topic is back")
    }

    func testAnImageLinkOpensAmongTheOtherImagesOfItsEntry() throws {
        let app = try openTopic()
        let link = app.links.matching(NSPredicate(format: "label BEGINSWITH %@", "ikinci görsel")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 15), app.debugDescription)
        link.tap()
        XCTAssertTrue(app.staticTexts["2 / 3"].waitForExistence(timeout: 8))
    }

    func testOnlyTheEntriesCanBePulledToRefresh() throws {
        let app = try openTopic()
        let chip = app.buttons["tümü"]
        XCTAssertTrue(chip.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["görsel 1"].waitForExistence(timeout: 15))
        let loaded = topicLoads.value

        let grip = chip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grip.press(forDuration: 0.05, thenDragTo: grip.withOffset(CGVector(dx: 0, dy: 130)))
        XCTAssertFalse(topicLoads.wait(forMoreThan: loaded, timeout: 4), "The filter bar is not a list")

        let entries = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        entries.press(forDuration: 0.05, thenDragTo: entries.withOffset(CGVector(dx: 0, dy: 400)))
        XCTAssertTrue(topicLoads.wait(forMoreThan: loaded, timeout: 8))
    }

    private let topicLoads = LoadCounter()

    private func openTopic() throws -> XCUIApplication {
        continueAfterFailure = false
        let loads = topicLoads
        var address = ""
        let server = try TopicFixtureServer { method, route in
            guard method == "GET" else { return nil }
            if route.path.hasSuffix(".png") { return Self.image(at: route.path) }
            guard route.path.hasSuffix("--1234") else { return nil }
            loads.increase()
            return Self.topic(imagesAt: address)
        }
        address = try server.start()
        let app = XCUIApplication()
        app.launchEnvironment["EKSI_BASE_URL"] = address
        app.launchArguments = [
            "-onboardingState", "done",
            "-hasSeenEntryFilterSwipeOnboardingV2", "YES", "-isLoggedIn", "NO",
            "-entryLayoutStyle", "classic", "-homeNavigationStyle", "classicBottom",
        ]
        addTeardownBlock { @MainActor in
            app.terminate()
            server.stop()
        }
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", server.title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
        row.tap()
        return app
    }

    private nonisolated static func topic(imagesAt address: String) -> TopicFixtureServer.Reply {
        .html("""
            <h1 id="title" data-title="uzun başlık" data-slug="uzun" data-id="1234"></h1>
            <ul id="entry-item-list"><li data-author="deneme yazarı" data-author-id="5"><div class="content">
            <a href="\(address)/red.png">birinci görsel</a><br><br>
            <a href="\(address)/green.png">ikinci görsel</a><br><br>
            <a href="\(address)/blue.png">üçüncü görsel</a></div>
            <a class="entry-date permalink" href="/entry/101">01.01.2026</a></li></ul>
            """)
    }

    private nonisolated static func image(at path: String) -> TopicFixtureServer.Reply {
        let colors: [String: UIColor] = ["/red.png": .systemRed, "/green.png": .systemGreen]
        let size = CGSize(width: 300, height: 400)
        let data = UIGraphicsImageRenderer(size: size).pngData { context in
            (colors[path] ?? .systemBlue).setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        return .init(status: "200 OK", contentType: "image/png", body: data)
    }

    private func keepScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// Counted on the server's queue, read by the test.
private final class LoadCounter: @unchecked Sendable {
    private let condition = NSCondition()
    private var count = 0

    var value: Int { condition.withLock { count } }

    func increase() {
        condition.withLock {
            count += 1
            condition.broadcast()
        }
    }

    func wait(forMoreThan known: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        return condition.withLock {
            while count <= known {
                guard condition.wait(until: deadline) else { return count > known }
            }
            return true
        }
    }
}
