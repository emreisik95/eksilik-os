import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class CachedRemoteImageTests: XCTestCase {
    func testChangingURLInPlaceReplacesTheVisibleImage() async throws {
        let screen = try imageScreen("red")
        let (input, view) = (screen.input, screen.view)
        try await expectColor(.red, in: view)
        input.url = input.address("blue")
        try await expectColor(.blue, in: view)
        input.url = input.address("red")
        try await expectColor(.red, in: view)
    }

    func testALateResponseCannotReplaceTheNewVisibleURL() async throws {
        try await verifySupersededRequest("slow")
    }

    func testALateFailureCannotReplaceTheNewVisibleURL() async throws {
        try await verifySupersededRequest("slow-invalid")
    }

    private func verifySupersededRequest(_ path: String) async throws {
        let screen = try imageScreen(path)
        let (input, view) = (screen.input, screen.view)
        let original = input.url
        defer { PixelTransport.finish(original) }
        let deadline = ContinuousClock.now + .seconds(4)
        while !PixelTransport.isWaiting(original) && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(PixelTransport.isWaiting(original))
        input.url = input.address("blue")
        try await expectColor(.blue, in: view)
        PixelTransport.finish(original)
        let url = try XCTUnwrap(URL(string: original))
        do {
            _ = try await screen.pipeline.image(for: url)
            XCTAssertEqual(path, "slow")
        } catch {
            XCTAssertEqual(path, "slow-invalid")
            XCTAssertEqual(error as? ImagePipelineError, .invalidImage)
        }
        // Allow the suspended old view task to resume after the shared download completes.
        try await Task.sleep(for: .milliseconds(100))
        try await expectColor(.blue, in: view)
    }

    func testRetryAfterInvalidImageLoadsTheReplacementOnTheSameScreen() async throws {
        let screen = try imageScreen("retry")
        let (input, view) = (screen.input, screen.view)
        let limit = ContinuousClock.now + .seconds(4)
        while retryButton(in: view) == nil && ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(20))
        }
        let button = try XCTUnwrap(retryButton(in: view))
        XCTAssertTrue(button.isEnabled)
        button.sendActions(for: .touchUpInside)
        try await expectColor(.blue, in: view)
        XCTAssertEqual(PixelTransport.count(input.url), 2)
    }

    func testDisabledRetryPreservesThePlaceholderUntilAValidURLArrives() async throws {
        let screen = try imageScreen("red", showsRetry: false)
        try await expectColor(.red, in: screen.view)
        screen.input.url = "ftp://image-fixture.invalid/rejected"
        let limit = ContinuousClock.now + .seconds(4)
        while retryButton(in: screen.view) == nil && ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(20))
        }
        let button = try XCTUnwrap(retryButton(in: screen.view))
        XCTAssertFalse(button.isEnabled)
        screen.input.url = screen.input.address("blue")
        try await expectColor(.blue, in: screen.view)
    }

    private struct Screen {
        let input: PixelInput
        let view: UIView
        let pipeline: ImagePipeline
    }

    private func imageScreen(_ color: String, showsRetry: Bool = true) throws -> Screen {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PixelTransport.self]
        let session = URLSession(configuration: config)
        let input = PixelInput(color)
        let pipeline = ImagePipeline(session: session)
        let content = PixelScreen(input: input, pipeline: pipeline, showsRetry: showsRetry)
        let controller = UIHostingController(rootView: content)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
        addTeardownBlock { @MainActor in
            window.isHidden = true
            session.invalidateAndCancel()
            PixelTransport.forget(input.url)
        }
        return Screen(input: input, view: controller.view, pipeline: pipeline)
    }

    private enum Primary { case red, blue }

    private func expectColor(
        _ color: Primary, in view: UIView, file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        let deadline = ContinuousClock.now + .seconds(4)
        var pixel = [UInt8]()
        repeat {
            view.layoutIfNeeded()
            pixel = try fixtureCenterPixel(in: view)
            if color == .red && pixel[0] > 220 && pixel[2] < 35 { return }
            if color == .blue && pixel[2] > 220 && pixel[0] < 35 { return }
            try await Task.sleep(for: .milliseconds(30))
        } while ContinuousClock.now < deadline
        XCTFail("Expected a rendered \(color) image, found RGBA \(pixel)", file: file, line: line)
    }

    private func retryButton(in view: UIView) -> HostedSelectionButton? {
        if let button = view as? HostedSelectionButton { return button }
        return view.subviews.lazy.compactMap { self.retryButton(in: $0) }.first
    }
}

private final class PixelInput: ObservableObject {
    private let base = "https://image-fixture.invalid/" + UUID().uuidString + "/"
    @Published var url: String
    init(_ path: String) { url = base + path }
    func address(_ path: String) -> String { base + path }
}

private struct PixelScreen: View {
    @ObservedObject var input: PixelInput
    let pipeline: ImagePipeline
    let showsRetry: Bool

    var body: some View {
        CachedRemoteImage(url: input.url, showsRetry: showsRetry, pipeline: pipeline)
            .buttonStyle(HostedSelectionStyle())
            .frame(width: 180, height: 180)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private final class PixelTransport: URLProtocol {
    private static let lock = NSLock()
    private static var attempts = [String: Int]()

    private static var waiting = [String: () -> Void]()

    static func isWaiting(_ url: String) -> Bool { lock.withLock { waiting[url] != nil } }
    static func finish(_ url: String) {
        let reply = lock.withLock { waiting.removeValue(forKey: url) }
        reply?()
    }
    static func count(_ url: String) -> Int { lock.withLock { attempts[url] ?? 0 } }
    static func forget(_ url: String) { lock.withLock { attempts[url] = nil } }
    override static func canInit(with request: URLRequest) -> Bool { request.url?.host == "image-fixture.invalid" }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        else { return XCTFail("Invalid image fixture request") }
        let retry = url.lastPathComponent == "retry"
        let first = retry && Self.lock.withLock {
            Self.attempts[url.absoluteString, default: 0] += 1
            return Self.attempts[url.absoluteString] == 1
        }
        let red = "iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAEElEQVR4nGP4z8AA"
            + "RwzEcQCukw/x0F8jngAAAABJRU5ErkJggg=="
        let blue = "iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAEElEQVR4nGNgYPiP"
            + "hIjiAACOsw/xs6MvMwAAAABJRU5ErkJggg=="
        let png = url.lastPathComponent != "blue" && !retry ? red : blue
        guard let bytes = Data(base64Encoded: png) else { return XCTFail("Invalid PNG fixture") }
        let payload = first || url.lastPathComponent == "slow-invalid" ? Data([0xff]) : bytes
        let reply: () -> Void = { [self] in
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: payload)
            client?.urlProtocolDidFinishLoading(self)
        }
        if url.lastPathComponent.hasPrefix("slow") {
            Self.lock.withLock { Self.waiting[url.absoluteString] = reply }
        } else {
            reply()
        }
    }
}
