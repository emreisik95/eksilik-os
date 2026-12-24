import Foundation
import Kanna

/// Pictures uploaded to the site are linked by code, `soz.lk/i/kod` or
/// `eksisozluk.com/img/kod`. Neither address is the picture itself: both open
/// a page that names the file on the CDN.
enum SozlukImageLink {
    static func code(in url: URL) -> String? {
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count == 2, !parts[1].isEmpty,
              parts[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }

        switch (url.host?.lowercased(), parts[0].lowercased()) {
        case ("soz.lk", "i"), ("eksisozluk.com", "img"), ("www.eksisozluk.com", "img"):
            return parts[1]
        default:
            return nil
        }
    }

    /// Checking for the code keeps a removed picture's page, which carries only
    /// the site's own artwork, from passing for the picture.
    static func imageURL(inPage html: String, code: String) -> URL? {
        guard let doc = HTMLParser.parse(html) else { return nil }
        let candidates = [
            doc.at_css("img#image")?["src"],
            doc.at_css("meta[property='og:image']")?["content"],
        ]
        return candidates.lazy
            .compactMap { $0 }
            .compactMap(ImageURLNormalizer.normalize)
            .first { $0.path.contains(code) && self.code(in: $0) == nil }
    }
}
