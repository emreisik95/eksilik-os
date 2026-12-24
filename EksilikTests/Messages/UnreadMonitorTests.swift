import XCTest
@testable import EksilikApp

@MainActor
final class UnreadMonitorTests: XCTestCase {
    private static let light = "/top/led"
    private static let dark = #"{"HasMessages":false,"HasEvents":false,"HasTrash":false}"#
    private static let events = #"{"HasMessages":false,"HasEvents":true,"HasTrash":false}"#
    private static let both = #"{"HasMessages":true,"HasEvents":true,"HasTrash":true}"#

    private struct Setup {
        let monitor: UnreadMonitor
        let session: SessionManager
        let notifier: NotifierSpy
        let site: SiteFixture
    }

    private func setup(_ status: String, loggedIn: Bool = true, allowed: Bool = true) throws -> Setup {
        let defaults = try temporaryDefaults()
        let site = SiteFixture([Self.light: status])
        let session = SessionManager(defaults: defaults, clearLocalData: {})
        if loggedIn { session.onLoginSuccess(username: "ay") }
        let notifier = NotifierSpy(allowed: allowed)
        let monitor = UnreadMonitor(
            session: session, client: client(for: site), defaults: defaults, notifier: notifier
        )
        return Setup(monitor: monitor, session: session, notifier: notifier, site: site)
    }

    func testLightsReachTheSessionAndGoOutAgainWithoutNotificationsBeingOn() async throws {
        let test = try setup(Self.both)
        await test.monitor.refresh(notifies: true)
        XCTAssertTrue(test.session.hasUnreadEvents && test.session.hasUnreadMessages)

        // Pages never say whether a light is on, so one must not turn it off.
        test.session.updateFromHTML(MessagePageFixture.loggedInNav)
        XCTAssertTrue(test.session.hasUnreadEvents && test.session.hasUnreadMessages)

        await test.site.set(Self.dark, for: Self.light)
        await test.monitor.refresh(notifies: true)
        XCTAssertFalse(test.session.hasUnreadEvents || test.session.hasUnreadMessages)
        XCTAssertTrue(test.notifier.shown.isEmpty)
        XCTAssertNil(test.notifier.badge)
    }

    func testANotificationIsPostedOncePerLightAndAgainAfterItWentOut() async throws {
        let test = try setup(Self.dark)
        await test.monitor.requestAlerts(true)
        XCTAssertTrue(test.monitor.alertsEnabled)

        await test.site.set(Self.events, for: Self.light)
        await test.monitor.refresh(notifies: true)
        await test.monitor.refresh(notifies: true)
        XCTAssertEqual(test.notifier.shown, [.events])
        XCTAssertEqual(test.notifier.badge, 1)

        await test.site.set(Self.both, for: Self.light)
        await test.monitor.refresh(notifies: true)
        XCTAssertEqual(test.notifier.shown, [.events, .messages])
        XCTAssertEqual(test.notifier.badge, 2)

        await test.site.set(Self.dark, for: Self.light)
        await test.monitor.refresh(notifies: true)
        XCTAssertEqual(test.notifier.badge, 0)
        XCTAssertEqual(Set(test.notifier.cleared.suffix(2)), [.events, .messages])

        await test.site.set(Self.events, for: Self.light)
        await test.monitor.refresh(notifies: true)
        XCTAssertEqual(test.notifier.shown, [.events, .messages, .events])
    }

    func testWhatWasSeenOnScreenIsNotNotifiedLater() async throws {
        let test = try setup(Self.events)
        await test.monitor.requestAlerts(true)
        await test.monitor.refresh()
        await test.monitor.refresh(notifies: true)
        XCTAssertTrue(test.notifier.shown.isEmpty)
        XCTAssertEqual(test.notifier.badge, 1)
    }

    func testABackgroundRefreshPostsWhatIsNew() async throws {
        let test = try setup(Self.dark)
        await test.monitor.requestAlerts(true)
        await test.site.set(Self.events, for: Self.light)
        await test.monitor.runInBackground()
        XCTAssertEqual(test.notifier.shown, [.events])
        XCTAssertTrue(test.session.hasUnreadEvents)
    }

    func testRefusedPermissionLeavesAlertsOffAndSaysWhy() async throws {
        let test = try setup(Self.events, allowed: false)
        await test.monitor.requestAlerts(true)
        XCTAssertFalse(test.monitor.alertsEnabled)
        XCTAssertTrue(test.monitor.needsSystemPermission)
    }

    func testPermissionTakenAwayInSettingsTurnsTheSwitchOff() async throws {
        let test = try setup(Self.events)
        await test.monitor.requestAlerts(true)
        test.notifier.allowed = false
        await test.monitor.refresh(notifies: true)
        XCTAssertFalse(test.monitor.alertsEnabled)
        XCTAssertTrue(test.notifier.shown.isEmpty)
        XCTAssertTrue(test.session.hasUnreadEvents)
    }

    func testGuestsAreNotAskedAboutAndBadAnswersChangeNothing() async throws {
        let guest = try setup(Self.both, loggedIn: false)
        await guest.monitor.refresh(notifies: true)
        let fetched = await guest.site.fetched
        XCTAssertTrue(fetched.isEmpty)

        let test = try setup(Self.events)
        await test.monitor.refresh()
        await test.site.set("<html>bir dakika…</html>", for: Self.light)
        await test.monitor.refresh()
        XCTAssertTrue(test.session.hasUnreadEvents)
    }

    func testLoggingOutForgetsTheLastAccountsLights() async throws {
        let test = try setup(Self.dark)
        await test.monitor.requestAlerts(true)
        await test.site.set(Self.events, for: Self.light)
        await test.monitor.refresh(notifies: true)
        test.session.updateFromHTML("<a id='top-login-link'>giriş</a>")
        XCTAssertFalse(test.session.hasUnreadEvents)
        XCTAssertEqual(test.notifier.badge, 0)

        test.session.onLoginSuccess(username: "gün")
        await test.monitor.refresh(notifies: true)
        XCTAssertEqual(test.notifier.shown, [.events, .events])
    }

    func testNotificationLinksOpenTheirOwnScreens() throws {
        let router = DeepLinkRouter()
        router.handle(try XCTUnwrap(URL(string: UnreadStatus.Alert.events.link)))
        XCTAssertEqual(router.selectedMainTab, .events)
        XCTAssertNil(router.consumeRoute())

        router.handle(try XCTUnwrap(URL(string: UnreadStatus.Alert.messages.link)))
        XCTAssertEqual(router.selectedMainTab, .home)
        XCTAssertEqual(router.consumeRoute(), .messageList)
    }

    func testEventsBadgeAppearsOnlyOnTheEventsTab() {
        func badge(_ tab: MainTab) -> Int? {
            MessageNotificationPolicy.badgeValue(for: tab, hasUnreadMessages: false, hasUnreadEvents: true)
        }
        XCTAssertEqual(badge(.events), 1)
        XCTAssertNil(badge(.profile))
        XCTAssertNil(badge(.home))
    }
}

@MainActor
private final class NotifierSpy: UnreadNotifier {
    var allowed: Bool
    private(set) var shown: [UnreadStatus.Alert] = []
    private(set) var cleared: [UnreadStatus.Alert] = []
    private(set) var badge: Int?

    init(allowed: Bool) { self.allowed = allowed }

    func requestPermission() async -> Bool { allowed }
    func isAllowed() async -> Bool { allowed }
    func show(_ alert: UnreadStatus.Alert) async { shown.append(alert) }
    func clear(_ alerts: [UnreadStatus.Alert]) { cleared += alerts }
    func setBadge(_ count: Int) { badge = count }
}
