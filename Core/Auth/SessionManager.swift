import Foundation
import Combine

@MainActor
final class SessionManager: ObservableObject {
    static let shared = SessionManager()

    @Published var isLoggedIn: Bool = false
    @Published var username: String?
    @Published var hasUnreadMessages: Bool = false
    @Published var hasUnreadEvents: Bool = false
    @Published private(set) var csrfToken: String?
    @Published var isPaidMember: Bool = false
    @Published private(set) var profileAvatarURL: String?

    private static let profileAvatarURLKey = "profileAvatarURL"

    private let defaults: UserDefaults
    private let client: HTTPClient
    private let clearLocalData: () -> Void

    init(
        defaults: UserDefaults = .standard,
        client: HTTPClient = .shared,
        clearLocalData: @escaping () -> Void = SessionPrivacyCleanup.perform
    ) {
        self.defaults = defaults
        self.client = client
        self.clearLocalData = clearLocalData
        isLoggedIn = defaults.bool(forKey: "isLoggedIn")
        username = defaults.string(forKey: "username")
        isPaidMember = defaults.bool(forKey: "isPaidMember")
        profileAvatarURL = defaults.string(forKey: Self.profileAvatarURLKey)
    }

    func updateFromHTML(_ html: String) {
        let state = AuthParser.parseAuthState(html: html)

        // Pages without authentication navigation cannot prove a logout.
        guard !state.isIndeterminate else {
            csrfToken = MessageSendPolicy.retainedToken(current: csrfToken, incoming: state.csrfToken)
            return
        }

        if isLoggedIn && !state.isLoggedIn {
            clearSession()
            return
        }

        if state.isLoggedIn,
           let incomingUsername = state.username,
           !ProfileIdentityPolicy.matchesAuthenticatedUser(
                authenticatedUsername: username,
                profileUsername: incomingUsername
           ) {
            clearProfileAvatar()
        }

        isLoggedIn = state.isLoggedIn
        username = state.username
        // Pages come without their unread lights, so a page can turn one on but
        // its silence says nothing. `applyUnread` is what turns them off.
        if state.hasUnreadMessages { hasUnreadMessages = true }
        if state.hasUnreadEvents { hasUnreadEvents = true }
        csrfToken = MessageSendPolicy.retainedToken(current: csrfToken, incoming: state.csrfToken)

        // Detect paid membership: free users see subscription prompts
        if state.isLoggedIn {
            isPaidMember = !html.contains("open-subscription-popup") && !html.contains("reklamsız üyeliğe")
        } else {
            isPaidMember = false
        }

        defaults.set(state.isLoggedIn, forKey: "isLoggedIn")
        defaults.set(isPaidMember, forKey: "isPaidMember")
        if let name = state.username {
            defaults.set(name, forKey: "username")
        }
    }

    func applyUnread(_ status: UnreadStatus) {
        guard isLoggedIn else { return }
        if hasUnreadMessages != status.hasMessages { hasUnreadMessages = status.hasMessages }
        if hasUnreadEvents != status.hasEvents { hasUnreadEvents = status.hasEvents }
    }

    func onLoginSuccess(username: String? = nil) {
        isLoggedIn = true
        if let name = username, !name.isEmpty {
            if !ProfileIdentityPolicy.matchesAuthenticatedUser(
                authenticatedUsername: self.username,
                profileUsername: name
            ) {
                clearProfileAvatar()
            }
            self.username = name
            defaults.set(name, forKey: "username")
        }
        defaults.set(true, forKey: "isLoggedIn")
    }

    func updateProfileIdentity(username profileUsername: String, avatarURL: String?) {
        guard ProfileIdentityPolicy.matchesAuthenticatedUser(
            authenticatedUsername: username,
            profileUsername: profileUsername
        ) else { return }

        let normalized = avatarURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        profileAvatarURL = normalized?.isEmpty == false ? normalized : nil
        if let profileAvatarURL {
            defaults.set(profileAvatarURL, forKey: Self.profileAvatarURLKey)
        } else {
            defaults.removeObject(forKey: Self.profileAvatarURLKey)
        }
    }

    func logout() {
        Task {
            _ = try? await client.fetchHTML(for: .logout)
        }
        clearSession()
    }

    private func clearSession() {
        isLoggedIn = false
        username = nil
        hasUnreadMessages = false
        hasUnreadEvents = false
        csrfToken = nil
        isPaidMember = false
        defaults.set(false, forKey: "isLoggedIn")
        defaults.set(false, forKey: "isPaidMember")
        defaults.removeObject(forKey: "username")
        clearProfileAvatar()
        clearLocalData()
    }

    private func clearProfileAvatar() {
        profileAvatarURL = nil
        defaults.removeObject(forKey: Self.profileAvatarURLKey)
    }
}
