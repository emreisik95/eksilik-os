import SwiftUI

struct UnreadAlertsRow: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var preferences: UserPreferences
    @ObservedObject private var unread = UnreadMonitor.shared

    var body: some View {
        let metrics = SettingsPresentationPolicy.layoutMetrics(fontSize: preferences.selectedFontSize)
        HStack(spacing: 12 * metrics.scale) {
            SettingsRowIcon(systemImage: "bell.badge")
            VStack(alignment: .leading, spacing: 3 * metrics.scale) {
                Text("olay ve mesaj bildirimleri")
                    .settingsFont(baseSize: 17)
                    .foregroundColor(themeManager.current.labelColor)
                Text("uygulama kapalıyken iOS izin verdikçe bakılır, biraz geç gelebilir")
                    .settingsFont(baseSize: 12)
                    .foregroundColor(themeManager.current.dateColor)
            }
            Spacer(minLength: 8 * metrics.scale)
            Toggle("olay ve mesaj bildirimleri", isOn: Binding(
                get: { unread.alertsEnabled },
                set: { isOn in Task { await unread.requestAlerts(isOn) } }
            ))
            .labelsHidden()
            .tint(themeManager.current.accentColor)
            .accessibilityIdentifier("settings.unreadAlerts")
        }
        .padding(.horizontal, metrics.horizontalPadding)
        .frame(minHeight: metrics.rowMinimumHeight)
    }
}
