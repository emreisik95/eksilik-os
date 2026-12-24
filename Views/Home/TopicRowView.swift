import SwiftUI

struct TopicRowView: View {
    let topic: Topic
    let isEven: Bool
    var isRead = false
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var preferences: UserPreferences
    @ObservedObject private var experience = ReadingExperienceStore.shared

    var body: some View {
        HStack {
            Text(topic.title)
                .font(preferences.readingFont.font(size: CGFloat(preferences.selectedFontSize)))
                .foregroundColor(themeManager.current.labelColor.opacity(isRead ? 0.55 : 1))
                .lineLimit(2)

            Spacer()

            if !topic.entryCount.isEmpty, !experience.topicListStyle.showsCountInCapsule {
                Text(topic.entryCount)
                    .font(.system(size: CGFloat(preferences.selectedFontSize - 2)))
                    .foregroundColor(experience.topicListStyle == .striped
                        ? themeManager.current.entryCountColor
                        : themeManager.current.dateColor)
            } else if !topic.entryCount.isEmpty {
                Text(topic.entryCount)
                    .font(.system(size: CGFloat(preferences.selectedFontSize - 4)))
                    .foregroundColor(themeManager.current.entryCountColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(themeManager.current.entryCountColor.opacity(0.15))
                    )
            }
        }
        .padding(.vertical, 1)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isRead ? "okundu" : "")
    }
}

/// Row background and separators for the chosen topic list style.
struct TopicListRowStyle: ViewModifier {
    let isEven: Bool
    @EnvironmentObject private var themeManager: ThemeManager
    @ObservedObject private var experience = ReadingExperienceStore.shared

    func body(content: Content) -> some View {
        content
            .listRowBackground(background)
            .listRowSeparator(experience.topicListStyle.showsSeparators ? .automatic : .hidden)
    }

    private var background: Color {
        let style = experience.topicListStyle
        guard style.alternatesBackground else { return themeManager.current.backgroundColor }
        guard isEven else { return themeManager.current.cellSecondaryColor }
        // Light palettes use one colour for both cell surfaces, which would
        // leave the stripes invisible.
        return style == .striped ? themeManager.current.backgroundColor : themeManager.current.cellPrimaryColor
    }
}
