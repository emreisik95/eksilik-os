import SwiftUI

/// What is left of an entry after it was folded away with a swipe.
struct CollapsedEntryRow: View {
    let entry: Entry
    let onExpand: () -> Void

    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        Button(action: onExpand) {
            HStack(spacing: 8) {
                Text(entry.author.nick)
                    .fontWeight(.medium)
                    .foregroundColor(themeManager.current.accentColor)
                Text(entry.date)
                    .foregroundColor(themeManager.current.dateColor)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .foregroundColor(themeManager.current.dateColor)
            }
            .font(.footnote)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(themeManager.current.cellSecondaryColor)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(themeManager.current.separatorColor.opacity(0.25))
                .frame(height: 1)
        }
        .accessibilityLabel("daraltılmış entry, \(entry.author.nick), \(entry.date)")
        .accessibilityHint("genişletmek için dokun")
    }
}
