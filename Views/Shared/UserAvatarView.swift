import SwiftUI
import UIKit

/// A round profile picture that shows the first letter of the name while the
/// picture loads, and when there is none or it cannot be loaded.
struct UserAvatarView: View {
    let username: String
    let url: String?
    let size: CGFloat
    var pipeline: ImagePipeline = .shared

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Circle().fill(themeManager.current.accentColor.opacity(0.14))
            Text(String(username.prefix(1)).uppercased(with: Locale(identifier: "tr_TR")))
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundColor(themeManager.current.accentColor)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: url) { await load() }
    }

    @MainActor
    private func load() async {
        image = nil
        guard let url = url.flatMap(ImageURLNormalizer.normalize) else { return }
        let loaded = try? await pipeline.image(for: url)
        if !Task.isCancelled { image = loaded }
    }
}
