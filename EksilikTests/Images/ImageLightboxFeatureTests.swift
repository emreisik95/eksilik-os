import SwiftUI
import XCTest
@testable import EksilikApp

@MainActor
final class ImageLightboxFeatureTests: XCTestCase {
    func testOfflineGalleryDisplaysSelectedLocalFileAtTheClampedPage() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let red = try saveImage(.red, name: "first.png", in: directory)
        let green = try saveImage(.green, name: "second.png", in: directory)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        for index in [-1, 7] {
            let gallery = ImageGalleryPresentation(resolvedImageURLs: [red, red, green], initialIndex: index)
            let selection = try XCTUnwrap(gallery)
            let host = UIHostingController(rootView: ImageLightboxView(presentation: selection))
            window.rootViewController = host
            window.isHidden = false
            let expected = index < 0 ? 0 : 1
            var pixel = [UInt8]()
            for _ in 0..<30 {
                host.view.layoutIfNeeded()
                pixel = try fixtureCenterPixel(in: host.view)
                if pixel[expected] > 220 && pixel[1 - expected] < 35 { break }
                try await Task.sleep(nanoseconds: 40_000_000)
            }
            XCTAssertGreaterThan(pixel[expected], 220, "Gallery index \(index): \(pixel)")
            XCTAssertLessThan(pixel[1 - expected], 35, "Gallery index \(index): \(pixel)")
        }
    }

    private func saveImage(_ color: UIColor, name: String, in root: URL) throws -> URL {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20))
        let data = renderer.pngData { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        let url = root.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }
}
