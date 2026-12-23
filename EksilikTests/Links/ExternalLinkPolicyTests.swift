import XCTest
@testable import EksilikApp

final class ExternalLinkPolicyTests: XCTestCase {
    func testExternalMarkerForcesTextPresentationInsteadOfEmoji() {
        let html = #"<a href="https://x.com/example/status/1">kaynak</a>"#

        let marked = ExternalLinkPolicy.addingTextMarkers(to: html)

        XCTAssertTrue(marked.contains("kaynak \u{2197}\u{FE0E}"))
        XCTAssertFalse(marked.contains("\u{FE0F}"))
    }

    func testHrefAttributeSyntaxPreservesTheOriginalMarkup() {
        let marker = " " + ExternalLinkPolicy.textMarker
        let original = """
        Önce <A title="a>b" HREF = 'HTTP://example.com'>çağrı <em>yazı</em>
        son</A>. <a href=https://example.com/path>iki</a> &amp; <a href="/entry">üç</a>.
        """
        let expected = """
        Önce <A title="a>b" HREF = 'HTTP://example.com'>çağrı <em>yazı</em>
        son\(marker)</A>. <a href=https://example.com/path>iki\(marker)</a> &amp; <a href="/entry">üç</a>.
        """
        XCTAssertEqual(ExternalLinkPolicy.addingTextMarkers(to: original), expected)
        XCTAssertEqual(ExternalLinkPolicy.addingTextMarkers(to: expected), expected)
    }

    func testOnlyAnAnchorsOwnHTTPHrefGetsAMarker() {
        let original = """
        <a data-href="https://example.com" href="/entry">yerel</a>
        <a title=' href="https://example.com" ' href="#p">başlık</a>
        <a href="mailto:e@example.com">posta</a><a href="eksilik://home">ev</a>
        <!-- <a href="https://example.com">yorum</a> -->
        <span title='<a href="https://example.com">gizli</a>'>metin</span>
        <script>let text = '<a href="https://example.com">örnek</a>'</script>
        """
        XCTAssertEqual(ExternalLinkPolicy.addingTextMarkers(to: original), original)
    }

    func testSocialAndMediaLinksPreferInstalledNativeApps() throws {
        let urls = try [
            "https://x.com/example/status/1",
            "https://www.instagram.com/p/example/",
            "https://youtu.be/example",
            "https://m.youtube.com/watch?v=example",
            "https://www.tiktok.com/@example/video/1",
            "https://www.linkedin.com/posts/example",
        ].map { try XCTUnwrap(URL(string: $0)) }

        XCTAssertTrue(urls.allSatisfy(ExternalLinkPolicy.prefersNativeApp))
    }

    func testUnrelatedAndLookalikeDomainsStayInApp() throws {
        let unrelated = try XCTUnwrap(URL(string: "https://example.com/x.com"))
        let lookalike = try XCTUnwrap(URL(string: "https://notx.com/example"))

        XCTAssertFalse(ExternalLinkPolicy.prefersNativeApp(unrelated))
        XCTAssertFalse(ExternalLinkPolicy.prefersNativeApp(lookalike))
    }
}
