import SwiftUI
import Vision
import XCTest
@testable import EksilikApp

@MainActor
final class EntryRowLayoutTests: XCTestCase {
    func testEveryReadingStyleFitsPhoneWidthAndExpandsForMultilineContent() throws {
        let suite = "EntryRowLayoutTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = UserPreferences(defaults: defaults)
        let theme = ThemeManager()
        for style in EntryLayoutStyle.allCases {
            prefs.entryLayoutStyle = style
            let short = measure(text: "ilk satır", preferences: prefs, theme: theme)
            let long = measure(
                text: Array(repeating: "uzun bir entry içinde okunabilir metin", count: 10).joined(separator: " "),
                preferences: prefs, theme: theme
            )
            XCTAssertEqual(short.width, 320, accuracy: 1, style.name)
            XCTAssertEqual(long.width, 320, accuracy: 1, style.name)
            XCTAssertGreaterThan(short.height, 44, style.name)
            XCTAssertGreaterThan(long.height, short.height + 15, style.name)
        }
    }

    func testSharedImageIncludesReadableEntryAuthorAndWatermarkAcrossThemes() throws {
        let entry = Entry(
            id: "424242", contentHTML: "<p>Apricot orchard</p><p>Evening harvest</p>",
            author: Author(id: "7", nick: "Atlas Walker"), date: "12.10.2026",
            favoriteCount: 0, isFavorited: false, voteState: .none, authorId: "7", imageURLs: []
        )
        for theme in [AppTheme.light, .dark] {
            let image = try XCTUnwrap(EntryScreenshotRenderer(entry: entry, theme: theme.palette).render())
            XCTAssertEqual(image.size.width, 375, accuracy: 1)
            let attachment = XCTAttachment(image: image)
            attachment.name = "Shared entry in " + theme.name
            add(attachment)
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: XCTUnwrap(image.cgImage)).perform([request])
            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: " ").lowercased()
            for fragment in ["apricot orchard", "evening harvest", "atlas walker", "424242"] {
                XCTAssertTrue(text.contains(fragment), "Missing " + fragment + " in " + text)
            }
        }
    }

    func testGalleryHasRoomForItsThumbnailsAcrossReadingStyles() throws {
        let suite = "EntryGalleryTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = UserPreferences(defaults: defaults)
        let session = SessionManager(defaults: defaults)
        session.onLoginSuccess(username: "okur")
        let theme = ThemeManager()
        for style in EntryLayoutStyle.allCases {
            prefs.entryLayoutStyle = style
            let plain = measure(text: "Galeri", preferences: prefs, theme: theme, session: session)
            let gallery = measure(
                text: "Galeri", preferences: prefs, theme: theme, session: session,
                images: ["http://127.0.0.1:1/photo.png", "http://127.0.0.1:1/map.png"]
            )
            XCTAssertEqual(gallery.width, plain.width, accuracy: 1, style.name)
            XCTAssertGreaterThanOrEqual(gallery.height - plain.height, 90, style.name)
        }
    }

    private func measure(
        text: String, preferences: UserPreferences, theme: ThemeManager,
        session: SessionManager? = nil, images: [String] = []
    ) -> CGSize {
        let content = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 15)])
        let entry = Entry(
            id: "42", contentHTML: text, author: Author(id: "1", nick: "yazar"), date: "01.01.2026",
            favoriteCount: 3, isFavorited: false, voteState: .none, authorId: "1",
            imageURLs: images, parsedContent: content
        )
        let row = EntryRowView(
            entry: entry, isEven: true, onNavigate: { _ in },
            onFavorite: {}, onUpvote: {}, onDownvote: {}, onOpenImages: { _, _ in }
        )
        .environmentObject(theme)
        .environmentObject(session ?? SessionManager.shared)
        .environmentObject(preferences)
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
        let host = UIHostingController(rootView: row)
        return host.sizeThatFits(in: CGSize(width: 320, height: 4000))
    }
}
