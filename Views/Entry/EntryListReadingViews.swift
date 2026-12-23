import SwiftUI

/// Offers the page the reader left this topic on.
struct ReadingResumeBanner: View {
    @EnvironmentObject private var themeManager: ThemeManager
    let page: Int
    let onResume: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onResume) {
                HStack(spacing: 10) {
                    Image(systemName: "bookmark.fill")
                    Text("kaldığın yerden devam et · sayfa \(page)")
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .foregroundColor(themeManager.current.accentColor)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("entryList.resume")

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(themeManager.current.dateColor)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("öneriyi kapat")
        }
        .buttonStyle(.plain)
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .background(themeManager.current.cellSecondaryColor)
    }
}

/// Marks where a page begins while several are shown in one list.
struct EntryPageDivider: View {
    @EnvironmentObject private var themeManager: ThemeManager
    let page: Int

    var body: some View {
        Text("sayfa \(page)")
            .font(.caption.weight(.semibold))
            .foregroundColor(themeManager.current.dateColor)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(themeManager.current.cellSecondaryColor)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Loads the next page when it scrolls into view, and stays tappable so a
/// failed request can be repeated.
struct EntryNextPageFooter: View {
    @EnvironmentObject private var themeManager: ThemeManager
    let isLoading: Bool
    let didFail: Bool
    let onLoad: () -> Void

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
            } else {
                Button(didFail ? "yüklenemedi, tekrar dene" : "sonraki sayfa", action: onLoad)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(themeManager.current.accentColor)
                    .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .onAppear { if !didFail { onLoad() } }
    }
}

struct EntryFilterSwipeOnboardingView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "arrow.left.and.right.circle.fill")
                .font(.system(size: 54))
                .foregroundColor(themeManager.current.accentColor)

            VStack(spacing: 8) {
                Text("filtreler arasında gezin")
                    .font(.title3.bold())
                    .foregroundColor(themeManager.current.labelColor)
                Text("Tümü, bugün, şükela ve diğer filtreleri görmek için filtre şeridini sağa veya sola kaydır.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 10) {
                Image(systemName: "hand.draw")
                    .foregroundColor(themeManager.current.accentColor)
                Text("İstediğin görünüme geçmek için filtreye dokun.")
                    .font(.footnote)
                    .foregroundColor(themeManager.current.labelColor)
                Spacer()
            }
            .padding(12)
            .background(
                themeManager.current.cellSecondaryColor,
                in: RoundedRectangle(cornerRadius: 12)
            )

            Button(action: onDismiss) {
                Text("anladım")
                    .font(.body.weight(.semibold))
                    .foregroundColor(themeManager.current.backgroundColor)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        themeManager.current.accentColor,
                        in: RoundedRectangle(cornerRadius: 12)
                    )
            }
        }
        .padding(24)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
    }
}
