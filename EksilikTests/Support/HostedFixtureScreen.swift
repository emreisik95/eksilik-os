import SwiftUI
import UIKit
import Vision
import XCTest
@testable import EksilikApp

@MainActor
extension XCTestCase {
    func hostFixtureScreen(_ content: some View, width: CGFloat) throws -> UIWindow {
        let suite = "HostedFixtureScreen." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let host = UIHostingController(rootView: NavigationStack { content }
            .environment(\.horizontalSizeClass, width < 600 ? .compact : .regular)
            .environmentObject(ThemeManager())
            .environmentObject(SessionManager.shared)
            .environmentObject(UserPreferences(defaults: defaults)))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 844)
        window.rootViewController = host
        window.isHidden = false
        window.layoutIfNeeded()
        addTeardownBlock { @MainActor in
            window.isHidden = true
            defaults.removePersistentDomain(forName: suite)
        }
        return window
    }

    struct FixtureScreenLine: CustomStringConvertible {
        let text: String
        let box: CGRect
        var description: String { text }
    }

    func fixtureScreenText(_ window: UIWindow) async throws -> [FixtureScreenLine] {
        await Task.yield()
        let view = try XCTUnwrap(window.rootViewController?.view)
        view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Rendered fixture screen"
        add(attachment)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: XCTUnwrap(image.cgImage)).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let normalized = text.lowercased().folding(options: .diacriticInsensitive, locale: .current)
                .replacingOccurrences(of: "ı", with: "i")
            return FixtureScreenLine(text: normalized, box: observation.boundingBox)
        }
    }

    func fixtureCenterPixel(in view: UIView) throws -> [UInt8] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let pixel = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { context in
            context.cgContext.translateBy(x: -view.bounds.midX, y: -view.bounds.midY)
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        let image = try XCTUnwrap(pixel.cgImage)
        var bytes = [UInt8](repeating: 0, count: 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return bytes
    }
}

// Keep SwiftUI's real Button action and label, exposing its trigger as a hosted UIKit control.
struct HostedSelectionStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay {
            SelectionTrigger(trigger: configuration.trigger)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct SelectionTrigger: UIViewRepresentable {
    let trigger: () -> Void

    func makeUIView(context: Context) -> HostedSelectionButton {
        let button = HostedSelectionButton()
        button.addTarget(button, action: #selector(HostedSelectionButton.runSelection), for: .touchUpInside)
        return button
    }

    func updateUIView(_ uiView: HostedSelectionButton, context: Context) {
        uiView.trigger = trigger
        uiView.isEnabled = context.environment.isEnabled
    }
}

final class HostedSelectionButton: UIButton {
    var trigger: (() -> Void)?
    @objc func runSelection() { trigger?() }
}
