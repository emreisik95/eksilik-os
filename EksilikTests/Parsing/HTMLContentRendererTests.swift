import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class HTMLContentRendererTests: XCTestCase {
    func testStarReferencesPreserveUnicodeTextAndBecomeNavigableLinks() throws {
        let html = """
            ilk <sup><a data-query="yaz güneşi">*</a></sup> son
            <sup><a data-query="ay">*</a></sup>
            """
        let rendered = try XCTUnwrap(HTMLContentRenderer.render(
            html: html, fontSize: 15, fontName: "Helvetica", textColorHex: "#222222",
            linkColorHex: "#226622", spoilerBgHex: "#999999"
        ))
        XCTAssertTrue(rendered.string.contains("(bkz: yaz güneşi)"))
        XCTAssertTrue(rendered.string.contains("(bkz: ay)"))
        let full = NSRange(location: 0, length: rendered.length)
        var links: [String] = []
        rendered.enumerateAttribute(.link, in: full) { link, range, _ in
            if link != nil {
                links.append((rendered.string as NSString).substring(with: range))
            }
        }
        XCTAssertEqual(links, ["(bkz: yaz güneşi)", "(bkz: ay)"])
    }
}
