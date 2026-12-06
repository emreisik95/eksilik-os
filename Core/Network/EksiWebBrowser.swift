import WebKit

@MainActor
enum EksiWebBrowser {
    static func makeWebView(frame: CGRect = .zero) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        // Keep the site's mobile layout and let WebKit report its own browser identity.
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        return WKWebView(frame: frame, configuration: configuration)
    }
}
