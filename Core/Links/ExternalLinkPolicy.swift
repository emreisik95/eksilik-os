import Foundation

enum ExternalLinkPolicy {
    static let textMarker = "\u{2197}\u{FE0E}"

    private static let nativeAppDomains: Set<String> = [
        "x.com",
        "twitter.com",
        "instagram.com",
        "threads.net",
        "youtube.com",
        "youtu.be",
        "tiktok.com",
        "linkedin.com",
        "facebook.com",
        "fb.watch",
        "reddit.com",
        "redd.it",
        "twitch.tv",
        "spotify.com",
        "soundcloud.com",
        "pinterest.com",
        "snapchat.com",
        "bsky.app",
        "t.me",
        "telegram.me",
        "wa.me",
        "discord.com",
        "discord.gg",
    ]

    // Consume whole tags so a quoted attribute or a comment cannot introduce an anchor.
    private static let tag = #/
        <!-- (?s:.*?) (?: --> | \z )
        |
        < (?<closing>/?) (?<name>[a-zA-Z][a-zA-Z0-9:-]*) (?=[\s/>])
        (?<attributes> (?: [^"'<>] | "[^"]*" | '[^']*' )* ) >
        /#
    private static let attribute = #/
        (?<name> [^\s"'<>/=]+ )
        (?: \s* = \s* (?: "(?<doubleQuoted>[^"]*)" | '(?<singleQuoted>[^']*)' | (?<unquoted>[^\s"'<>]+) ) )?
        /#
    private static let rawTextElements: Set<String> = ["script", "style", "textarea", "title"]

    static func addingTextMarkers(to html: String) -> String {
        var result = ""
        var copiedThrough = html.startIndex
        var markAnchor = false
        var rawTextElement: String?

        for tag in html.matches(of: tag) {
            guard let name = tag.name?.lowercased(), let attributes = tag.attributes else { continue }
            let isClosing = tag.closing == "/"
            if let rawName = rawTextElement {
                if isClosing && name == rawName { rawTextElement = nil }
                continue
            }
            if !isClosing && rawTextElements.contains(name) { rawTextElement = name }
            guard name == "a" else { continue }
            if isClosing {
                let beforeClose = html[copiedThrough..<tag.range.lowerBound]
                if markAnchor && !beforeClose.hasSuffix(textMarker) {
                    result += beforeClose + " " + textMarker
                    copiedThrough = tag.range.lowerBound
                }
                markAnchor = false
            } else {
                markAnchor = hasWebDestination(in: attributes)
            }
        }
        return result + html[copiedThrough...]
    }

    private static func hasWebDestination(in attributes: Substring) -> Bool {
        guard let href = attributes.matches(of: attribute).first(where: { $0.name.lowercased() == "href" }),
              let value = href.doubleQuoted ?? href.singleQuoted ?? href.unquoted else { return false }
        let url = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return url.hasPrefix("https://") || url.hasPrefix("http://")
    }

    static func prefersNativeApp(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else {
            return false
        }

        return nativeAppDomains.contains { domain in
            host == domain || host.hasSuffix(".\(domain)")
        }
    }
}
