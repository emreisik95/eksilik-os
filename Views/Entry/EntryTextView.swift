import SwiftUI
import UIKit
import SafariServices

struct EntryTextView: UIViewRepresentable {
    typealias URLOpener = (URL, [UIApplication.OpenExternalURLOptionsKey: Any], @escaping (Bool) -> Void) -> Void

    let attributedText: NSAttributedString?
    var onInternalLink: ((String) -> Void)?
    var onImageLink: ((String) -> Void)?
    @EnvironmentObject var themeManager: ThemeManager

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isScrollEnabled = false
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0)
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.lineBreakMode = .byWordWrapping
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentHuggingPriority(.defaultHigh, for: .vertical)
        textView.delegate = context.coordinator
        textView.dataDetectorTypes = []

        if let attr = attributedText {
            textView.attributedText = attr
        }
        textView.tintColor = UIColor(themeManager.current.linkColor)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.onInternalLink = onInternalLink
        context.coordinator.onImageLink = onImageLink
        let content = attributedText ?? NSAttributedString(string: "")
        if textView.attributedText != content {
            textView.attributedText = content
            textView.invalidateIntrinsicContentSize()
        }
        textView.tintColor = UIColor(themeManager.current.linkColor)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        return CGSize(width: width, height: size.height)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    class Coordinator: NSObject, UITextViewDelegate {
        var openURL: URLOpener = { url, options, completion in
            UIApplication.shared.open(url, options: options, completionHandler: completion)
        }

        var onInternalLink: ((String) -> Void)?
        var onImageLink: ((String) -> Void)?

        func textView(_ textView: UITextView, shouldInteractWith URL: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
            guard interaction == .invokeDefaultAction else { return true }
            let link = URL.absoluteString

            if ImageURLNormalizer.isImageURL(link),
               let normalized = ImageURLNormalizer.normalize(link)?.absoluteString {
                if let onImageLink {
                    onImageLink(normalized)
                } else {
                    presentInAppBrowser(URL, from: textView)
                }
                return false
            }

            // Relative HTML links are rendered as applewebdata URLs. Pass the
            // untouched URL to the shared policy so query delimiters are not lost.
            if URL.scheme?.lowercased() == "applewebdata" {
                onInternalLink?(link)
                return false
            }

            // eksisozluk.com links — treat as internal
            let isWebURL = ["http", "https"].contains(URL.scheme?.lowercased())
            if isWebURL, let host = URL.host?.lowercased(),
               host == "eksisozluk.com" || host == "www.eksisozluk.com" {
                if let onInternalLink {
                    onInternalLink(link)
                } else {
                    presentInAppBrowser(URL, from: textView)
                }
                return false
            }

            // Social/media links — prefer the installed app via universal links.
            if isWebURL {
                if ExternalLinkPolicy.prefersNativeApp(URL) {
                    openURL(URL, [.universalLinksOnly: true]) { [weak self, weak textView] opened in
                        guard !opened, let textView else { return }
                        self?.presentInAppBrowser(URL, from: textView)
                    }
                } else {
                    presentInAppBrowser(URL, from: textView)
                }
                return false
            }

            return true
        }

        private func presentInAppBrowser(_ url: URL, from textView: UITextView) {
            guard let root = textView.window?.rootViewController else { return }
            root.present(SFSafariViewController(url: url), animated: true)
        }
    }
}

extension Color {
    var hexString: String {
        let uiColor = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
