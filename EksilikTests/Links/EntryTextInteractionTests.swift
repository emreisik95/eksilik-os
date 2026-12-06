import SafariServices
import SwiftUI
import UIKit
import XCTest

@testable import EksilikApp

@MainActor
final class EntryTextInteractionTests: XCTestCase {
    private func interact(
        _ coordinator: EntryTextView.Coordinator, _ view: UITextView, _ value: String,
        gesture: UITextItemInteraction = .invokeDefaultAction
    ) throws -> Bool {
        let url = try XCTUnwrap(URL(string: value))
        return coordinator.textView(
            view, shouldInteractWith: url, in: NSRange(location: 0, length: 3), interaction: gesture)
    }

    func testHostedTextViewClearsPreviousEntryAndRoutesTapsToItsCurrentOwner() async throws {
        var callbacks: [String] = []
        func content(_ text: NSAttributedString?, owner: String) -> some View {
            EntryTextView(attributedText: text, onInternalLink: { _ in callbacks.append(owner) })
                .environmentObject(ThemeManager())
        }
        let first = NSAttributedString(string: "Önceki entry")
        let host = UIHostingController(rootView: content(first, owner: "first"))
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        func textView(in parent: UIView) -> UITextView? {
            if let view = parent as? UITextView { return view }
            return parent.subviews.lazy.compactMap { textView(in: $0) }.first
        }
        window.layoutIfNeeded()
        let view = try XCTUnwrap(textView(in: host.view))
        let delegate = try XCTUnwrap(view.delegate as? EntryTextView.Coordinator)
        XCTAssertEqual(view.attributedText.string, first.string)
        XCTAssertFalse(view.isEditable)
        XCTAssertFalse(view.isScrollEnabled)
        XCTAssertFalse(try interact(delegate, view, "https://eksisozluk.com/entry/42"))
        host.rootView = content(nil, owner: "second")
        await Task.yield()
        host.view.layoutIfNeeded()
        XCTAssertTrue(textView(in: host.view) === view)
        XCTAssertEqual(view.attributedText.string, "")
        XCTAssertFalse(try interact(delegate, view, "https://eksisozluk.com/entry/42"))
        XCTAssertEqual(callbacks, ["first", "second"])
    }

    func testImageInternalAndPlatformSchemesDispatchToExactlyOneOwner() throws {
        let coordinator = EntryTextView(attributedText: nil).makeCoordinator()
        let view = UITextView()
        var internalLinks: [String] = []
        var images: [String] = []
        coordinator.onInternalLink = { internalLinks.append($0) }
        coordinator.onImageLink = { images.append($0) }
        coordinator.openURL = { _, _, _ in XCTFail("Unexpected application launch") }
        let photo = "https://eksisozluk.com/files/image.JPG?size=2"
        XCTAssertFalse(try interact(coordinator, view, photo))
        XCTAssertEqual(images, [photo])
        let bkz = "applewebdata://A0B0/?q=swift%20%26%20ios"
        let internalURL = "https://WWW.EKSISOZLUK.COM/entry/17"
        for address in [bkz, internalURL] { XCTAssertFalse(try interact(coordinator, view, address)) }
        XCTAssertEqual(internalLinks, [bkz, internalURL])
        for address in ["mailto:reader@example.com", "tel:123", "custom://eksisozluk.com/route"] {
            XCTAssertTrue(try interact(coordinator, view, address))
        }
        XCTAssertEqual(images, [photo])
        XCTAssertEqual(internalLinks.count, 2)
    }

    func testContextMenuAndPreviewDoNotActivateImagesOrLaunchNavigation() throws {
        let coordinator = EntryTextView(attributedText: nil).makeCoordinator()
        let view = UITextView()
        coordinator.onInternalLink = { _ in XCTFail("Context menu activated an internal link") }
        coordinator.onImageLink = { _ in XCTFail("Preview opened the image gallery") }
        coordinator.openURL = { _, _, _ in XCTFail("Preview launched an external app") }
        for gesture in [UITextItemInteraction.presentActions, .preview] {
            for address in [
                "https://example.com/x.png", "https://eksisozluk.com/entry/8", "https://x.com/example",
            ] {
                XCTAssertTrue(try interact(coordinator, view, address, gesture: gesture))
            }
        }
    }

    func testInstalledUniversalAppWinsWhileRejectedOrOrdinaryWebLinksUseSafari() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let host = BrowserPresenter()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        let view = UITextView()
        host.view.addSubview(view)
        let coordinator = EntryTextView(attributedText: nil).makeCoordinator()
        let social = "https://x.com/example/status/12"
        var opened = true
        var systemCalls = 0
        coordinator.openURL = { url, options, completion in
            systemCalls += 1
            XCTAssertEqual(url.absoluteString, social)
            XCTAssertEqual(options[.universalLinksOnly] as? Bool, true)
            completion(opened)
        }
        XCTAssertFalse(try interact(coordinator, view, social))
        XCTAssertEqual(host.browsers.count, 0)
        opened = false
        XCTAssertFalse(try interact(coordinator, view, social))
        XCTAssertEqual(host.browsers.count, 1)
        XCTAssertFalse(try interact(coordinator, view, "HTTPS://example.com/article"))
        XCTAssertEqual(host.browsers.count, 2)
        XCTAssertEqual(systemCalls, 2)
        view.removeFromSuperview()
        XCTAssertFalse(try interact(coordinator, view, "https://example.com/detached"))
        XCTAssertEqual(host.browsers.count, 2)
    }

    func testFallbackAfterTextViewDeallocationCannotPresentFromAnotherWindow() throws {
        let coordinator = EntryTextView(attributedText: nil).makeCoordinator()
        var completion: ((Bool) -> Void)?
        coordinator.openURL = { _, _, callback in completion = callback }
        weak var released: UITextView?
        try autoreleasepool {
            let view = UITextView()
            released = view
            XCTAssertFalse(try interact(coordinator, view, "https://x.com/post"))
        }
        XCTAssertNil(released)
        let callback = try XCTUnwrap(completion)
        callback(false)
    }
}

@MainActor
private final class BrowserPresenter: UIViewController {
    private(set) var browsers: [SFSafariViewController] = []
    override func present(
        _ viewControllerToPresent: UIViewController, animated flag: Bool, completion: (() -> Void)? = nil
    ) {
        guard let browser = viewControllerToPresent as? SFSafariViewController else {
            return XCTFail("Unexpected presented controller")
        }
        browsers.append(browser)
        completion?()
    }
}
