import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

/// Finding and waiting for controls on a screen made with `hostFixtureScreen`.
@MainActor
extension XCTestCase {
    /// Every view of a kind on the screen, from top to bottom and from left to right.
    func hostedViews<Control: UIView>(of type: Control.Type, in window: UIWindow) -> [Control] {
        func search(_ view: UIView) -> [Control] {
            ((view as? Control).map { [$0] } ?? []) + view.subviews.flatMap(search)
        }
        window.layoutIfNeeded()
        return search(window).sorted { lhs, rhs in
            let left = lhs.convert(lhs.bounds, to: window)
            let right = rhs.convert(rhs.bounds, to: window)
            return abs(left.midY - right.midY) < 2 ? left.minX < right.minX : left.midY < right.midY
        }
    }

    func waitForScreen(
        _ failure: String = "The screen did not reach the expected state",
        file: StaticString = #filePath, line: UInt = #line,
        _ condition: () async throws -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let limit = clock.now.advanced(by: .seconds(8))
        while clock.now < limit {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail(failure, file: file, line: line)
        throw URLError(.timedOut)
    }

    /// Waits until the screen shows every text. Write them the way `fixtureScreenText` reports them.
    func waitForText(
        _ texts: String..., in window: UIWindow, file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        var seen: [String] = []
        for _ in 0..<12 {
            seen = try await fixtureScreenText(window).map(\.text)
            if texts.allSatisfy({ text in seen.contains { $0.contains(text) } }) { return }
            try await Task.sleep(for: .milliseconds(150))
        }
        XCTFail("Expected \(texts) in \(seen)", file: file, line: line)
    }

    func hostedPicture(of window: UIWindow) throws -> Data {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return try XCTUnwrap(image.pngData())
    }

    /// Scrolls the longest scroll view of the screen; 0 is its start and 1 its end.
    func scrollHostedScreen(_ window: UIWindow, to fraction: CGFloat) throws {
        let scroll = try XCTUnwrap(hostedViews(of: UIScrollView.self, in: window)
            .max { $0.contentSize.height < $1.contentSize.height })
        let start = -scroll.adjustedContentInset.top
        let end = max(start, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.setContentOffset(CGPoint(x: 0, y: start + (end - start) * fraction), animated: false)
        window.layoutIfNeeded()
    }
}
