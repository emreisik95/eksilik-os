import SwiftUI

/// Thumbnails of the images an entry links to.
struct EntryImageStrip: View {
    let imageURLs: [String]
    var size = CGSize(width: 160, height: 120)
    var cornerRadius: CGFloat = 6
    var spacing: CGFloat = 8
    let onOpen: (Int) -> Void

    var body: some View {
        if !imageURLs.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: spacing) {
                    ForEach(Array(imageURLs.enumerated()), id: \.element) { index, url in
                        CachedRemoteImage(url: url)
                            .frame(width: size.width, height: size.height)
                            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture { onOpen(index) }
                            .accessibilityElement()
                            .accessibilityLabel("görsel \(index + 1)")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { onOpen(index) }
                    }
                }
            }
        }
    }
}
