import BackgroundTasks
import Combine
import Foundation
import UserNotifications

/// Asks the site for its unread lights and turns them into tab badges and,
/// when the user wants them, notifications. The app has no server, so while it
/// is closed this only runs when iOS grants it a background refresh.
@MainActor
final class UnreadMonitor: ObservableObject {
    static let shared = UnreadMonitor()

    nonisolated static let refreshTaskID = "emre.isik.Eksilik.unread-refresh"
    private static let alertsEnabledKey = "unreadAlertsEnabled"
    private static let lastStatusKey = "unreadLastStatus"

    @Published private(set) var alertsEnabled: Bool
    /// Set when notifications were asked for but iOS does not allow them.
    @Published var needsSystemPermission = false

    private let session: SessionManager
    private let client: HTTPClient
    private let defaults: UserDefaults
    private let notifier: UnreadNotifier
    private var sessionObserver: AnyCancellable?

    init(
        session: SessionManager = .shared,
        client: HTTPClient = .shared,
        defaults: UserDefaults = .standard,
        notifier: UnreadNotifier = SystemUnreadNotifier()
    ) {
        self.session = session
        self.client = client
        self.defaults = defaults
        self.notifier = notifier
        alertsEnabled = defaults.bool(forKey: Self.alertsEnabledKey)
        sessionObserver = session.$isLoggedIn
            .dropFirst()
            .removeDuplicates()
            .filter { !$0 }
            .sink { [weak self] _ in self?.forget() }
    }

    /// - Parameter notifies: post what is new. Off while the app is on screen,
    ///   where the tab badge already says it.
    func refresh(notifies: Bool = false) async {
        guard session.isLoggedIn,
              let data = try? await client.fetchJSON(for: .unreadStatus),
              let status = try? JSONDecoder().decode(UnreadStatus.self, from: data),
              session.isLoggedIn, !Task.isCancelled else { return }

        let previous = lastStatus
        lastStatus = status
        session.applyUnread(status)

        guard alertsEnabled else { return }
        guard await notifier.isAllowed() else {
            // Turned off in iOS Settings since; the switch here should say so.
            setAlertsEnabled(false)
            return
        }
        notifier.clear(UnreadStatus.Alert.allCases.filter { !status.active.contains($0) })
        notifier.setBadge(status.active.count)
        if notifies {
            for alert in status.newAlerts(since: previous) { await notifier.show(alert) }
        }
    }

    func requestAlerts(_ isOn: Bool) async {
        guard isOn else {
            setAlertsEnabled(false)
            notifier.setBadge(0)
            notifier.clear(UnreadStatus.Alert.allCases)
            return
        }
        guard await notifier.requestPermission() else {
            needsSystemPermission = true
            return
        }
        setAlertsEnabled(true)
        await refresh()
    }

    /// iOS decides when the refresh really runs; this is only the earliest time.
    func scheduleBackgroundRefresh() {
        guard alertsEnabled, session.isLoggedIn else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("🔔 Background refresh not scheduled: \(error.localizedDescription)")
        }
    }

    /// Ends by itself before the time iOS allows, because the browser transport
    /// can wait longer than that and does not react to cancellation.
    func runInBackground() async {
        scheduleBackgroundRefresh()
        let finished = AsyncStream<Void> { continuation in
            let work = Task { @MainActor in
                await self.refresh(notifies: true)
                continuation.finish()
            }
            let limit = Task {
                try? await Task.sleep(nanoseconds: 24_000_000_000)
                continuation.finish()
            }
            continuation.onTermination = { _ in
                work.cancel()
                limit.cancel()
            }
        }
        for await _ in finished {}
    }

    private func setAlertsEnabled(_ isOn: Bool) {
        alertsEnabled = isOn
        defaults.set(isOn, forKey: Self.alertsEnabledKey)
        if !isOn { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskID) }
    }

    private func forget() {
        defaults.removeObject(forKey: Self.lastStatusKey)
        notifier.setBadge(0)
        notifier.clear(UnreadStatus.Alert.allCases)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskID)
    }

    private var lastStatus: UnreadStatus {
        get {
            defaults.data(forKey: Self.lastStatusKey)
                .flatMap { try? JSONDecoder().decode(UnreadStatus.self, from: $0) } ?? UnreadStatus()
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.lastStatusKey) }
    }
}

@MainActor
protocol UnreadNotifier {
    func requestPermission() async -> Bool
    func isAllowed() async -> Bool
    func show(_ alert: UnreadStatus.Alert) async
    func clear(_ alerts: [UnreadStatus.Alert])
    func setBadge(_ count: Int)
}

struct SystemUnreadNotifier: UnreadNotifier {
    static let linkKey = "link"

    nonisolated init() {}

    private var center: UNUserNotificationCenter { .current() }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
    }

    func isAllowed() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        return status != .denied && status != .notDetermined
    }

    func show(_ alert: UnreadStatus.Alert) async {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        content.userInfo = [Self.linkKey: alert.link]
        // One identifier per light, so a second one replaces the first.
        let request = UNNotificationRequest(identifier: alert.rawValue, content: content, trigger: nil)
        try? await center.add(request)
    }

    func clear(_ alerts: [UnreadStatus.Alert]) {
        center.removeDeliveredNotifications(withIdentifiers: alerts.map(\.rawValue))
    }

    func setBadge(_ count: Int) {
        center.setBadgeCount(count) { _ in }
    }
}
