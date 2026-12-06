import SwiftUI

struct ProfileMessageToolbarModifier: ViewModifier {
    let openMessages: () -> Void

    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var session: SessionManager

    func body(content: Content) -> some View {
        content.toolbar {
            if session.isLoggedIn {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: openMessages) {
                        Image(systemName: session.hasUnreadMessages ? "envelope.badge.fill" : "envelope")
                            .foregroundColor(messageColor)
                    }
                    .accessibilityLabel(L10n.Message.title)
                    .accessibilityValue(session.hasUnreadMessages ? "okunmamış mesaj var" : "")
                }
            }
        }
    }

    private var messageColor: Color {
        session.hasUnreadMessages
            ? themeManager.current.accentColor
            : themeManager.current.labelColor
    }
}
