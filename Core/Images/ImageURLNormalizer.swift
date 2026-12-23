import Foundation

enum ImageURLNormalizer {
    private static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "avif"]

    static func normalize(_ rawValue: String) -> URL? {
        var value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }

        value = decodeHTMLEntities(value)
        if value.hasPrefix("//") {
            value = "https:\(value)"
        }

        guard var components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              components.host?.isEmpty == false else {
            return nil
        }

        components.scheme = scheme
        return components.url
    }

    /// A profile picture's address, or nil for the site's stand-in drawing.
    static func avatar(_ rawValue: String?) -> String? {
        guard let rawValue else { return nil }
        let lowercased = rawValue.lowercased()
        guard !lowercased.contains("default-profile-picture"), !lowercased.hasSuffix(".svg") else { return nil }
        return normalize(rawValue)?.absoluteString
    }

    static func isImageURL(_ rawValue: String) -> Bool {
        guard let url = normalize(rawValue) else { return false }
        return imageExtensions.contains(url.pathExtension.lowercased()) || SozlukImageLink.code(in: url) != nil
    }

    static func normalizeStrings(_ rawValues: [String]) -> [String] {
        var seen = Set<String>()
        return rawValues.compactMap { rawValue in
            guard let value = normalize(rawValue)?.absoluteString,
                  seen.insert(value).inserted else {
                return nil
            }
            return value
        }
    }

    private static func decodeHTMLEntities(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&amp;", with: "&", options: .caseInsensitive)
            .replacingOccurrences(of: "&#38;", with: "&")
            .replacingOccurrences(of: "&#x26;", with: "&", options: .caseInsensitive)
            .replacingOccurrences(of: "&quot;", with: "\"", options: .caseInsensitive)
            .replacingOccurrences(of: "&#39;", with: "'")
    }
}

enum ImageRequestPolicy {
    static func referer(for url: URL) -> String {
        if url.host?.lowercased() == "seyler.ekstat.com" {
            return "https://eksiseyler.com/"
        }
        return "https://eksisozluk.com/"
    }
}

struct ImageGalleryPresentation: Identifiable, Equatable {
    let id = UUID()
    let imageURLs: [String]
    let initialIndex: Int
    let allowsLocalFiles: Bool

    init?(imageURLs: [String], initialIndex: Int) {
        let normalizedURLs = ImageURLNormalizer.normalizeStrings(imageURLs)
        guard !normalizedURLs.isEmpty else { return nil }

        self.imageURLs = normalizedURLs
        self.initialIndex = min(max(initialIndex, 0), normalizedURLs.count - 1)
        allowsLocalFiles = false
    }

    init?(resolvedImageURLs: [URL], initialIndex: Int) {
        var seen = Set<String>()
        let resolved = resolvedImageURLs.compactMap { url -> String? in
            let value: String?
            if url.isFileURL {
                value = url.absoluteString
            } else {
                value = ImageURLNormalizer.normalize(url.absoluteString)?.absoluteString
            }
            guard let value, seen.insert(value).inserted else { return nil }
            return value
        }
        guard !resolved.isEmpty else { return nil }

        imageURLs = resolved
        self.initialIndex = min(max(initialIndex, 0), resolved.count - 1)
        allowsLocalFiles = true
    }

    /// Where a tapped image link sits among the images of its entry, so the
    /// others stay a swipe away. A link outside them is shown on its own.
    static func position(of link: String, in imageURLs: [String]) -> (imageURLs: [String], index: Int) {
        let images = ImageURLNormalizer.normalizeStrings(imageURLs)
        guard let address = ImageURLNormalizer.normalize(link)?.absoluteString,
              let index = images.firstIndex(of: address) else { return ([link], 0) }
        return (images, index)
    }
}
