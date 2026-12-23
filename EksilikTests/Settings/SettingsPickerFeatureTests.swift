import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class SettingsPickerFeatureTests: XCTestCase {
    func testEveryNavigationChoicePersistsAndRendersADifferentLivePreview() async throws {
        let defaults = try isolatedDefaults()
        let preferences = UserPreferences(defaults: defaults)
        let window = try host(HomeNavigationStylePickerView(), preferences: preferences)
        var previews = Set<Data>()
        for (index, style) in HomeNavigationStyle.allCases.enumerated() {
            let buttons = try await controls(in: window, minimum: HomeNavigationStyle.allCases.count)
            buttons[index].sendActions(for: .touchUpInside)
            XCTAssertEqual(preferences.homeNavigationStyle, style)
            XCTAssertEqual(UserPreferences(defaults: defaults).homeNavigationStyle, style)
            try await Task.sleep(for: .milliseconds(280))
            window.layoutIfNeeded()
            // The live sample is 270 points high, immediately above the heading and grid.
            let firstRow = buttons[0].convert(buttons[0].bounds, to: window).minY
            let sample = CGRect(x: 24, y: firstRow - 328, width: window.bounds.width - 48, height: 270)
            XCTAssertTrue(window.bounds.contains(sample), "Expected the live sample above the options")
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: sample.size, format: format).image { context in
                context.cgContext.translateBy(x: -sample.minX, y: -sample.minY)
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            previews.insert(try XCTUnwrap(image.pngData()))
        }
        XCTAssertEqual(previews.count, HomeNavigationStyle.allCases.count)
    }

    func testIconButtonsSendRegisteredNamesAndChangeSelectionOnlyAfterSystemSuccess() async throws {
        let model = IconSelection()
        let system = AlternateIconSystem(isSupported: { true }, apply: model.request)
        let picker = AppIconPickerView(selectedIconName: model.binding, system: system)
        let window = try host(picker)
        let buttons = try await controls(in: window, minimum: 2)
        buttons[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(model.requests, ["AlternateIcon"])
        XCTAssertNil(model.name)
        let approve = try XCTUnwrap(model.reply)
        approve(nil)
        try await waitUntil { model.name == "AlternateIcon" }
        let updated = try await controls(in: window, minimum: 2)
        updated[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(model.requests, ["AlternateIcon", nil])
        let restore = try XCTUnwrap(model.reply)
        restore(nil)
        try await waitUntil { model.name == nil }
    }

    func testIconFailureAndUnsupportedDevicePreserveTheExistingSelection() async throws {
        for supported in [true, false] {
            let model = IconSelection()
            model.name = "AlternateDictionary"
            let system = AlternateIconSystem(isSupported: { supported }, apply: model.request)
            let window = try host(AppIconPickerView(selectedIconName: model.binding, system: system))
            let buttons = try await controls(in: window, minimum: 2)
            buttons[1].sendActions(for: .touchUpInside)
            let message: String
            if supported {
                message = "Fixture icon unavailable"
                let reject = try XCTUnwrap(model.reply)
                reject(NSError(domain: "IconFixture", code: 1, userInfo: [NSLocalizedDescriptionKey: message]))
            } else {
                message = "bu cihaz alternatif uygulama ikonlarını desteklemiyor"
                XCTAssertTrue(model.requests.isEmpty)
            }
            try await waitUntil { window.rootViewController?.presentedViewController is UIAlertController }
            let alert = try XCTUnwrap(window.rootViewController?.presentedViewController as? UIAlertController)
            XCTAssertEqual(alert.title, "ikon değiştirilemedi")
            XCTAssertEqual(alert.message, message)
            XCTAssertEqual(model.name, "AlternateDictionary")
            alert.dismiss(animated: false)
            window.isHidden = true
        }
    }

    func testServerFieldEditsPersistImmediatelyWithoutSubmittingOrMakingRequests() async throws {
        let defaults = try isolatedDefaults()
        let preferences = UserPreferences(defaults: defaults)
        let binding = Binding(get: { preferences.baseURL }, set: { preferences.baseURL = $0 })
        let window = try host(ServerSettingsView(baseURL: binding), preferences: preferences)
        try await waitUntil { !self.views(of: UITextField.self, in: window).isEmpty }
        let field = try XCTUnwrap(views(of: UITextField.self, in: window).first)
        XCTAssertEqual(field.text, preferences.baseURL)
        XCTAssertEqual(field.keyboardType, .URL)
        XCTAssertEqual(field.autocapitalizationType, .none)
        XCTAssertEqual(field.autocorrectionType, .no)
        let address = "https://settings-fixture.invalid"
        field.text = address
        field.sendActions(for: .editingChanged)
        try await waitUntil { preferences.baseURL == address }
        XCTAssertEqual(UserPreferences(defaults: defaults).baseURL, address)
    }

    private func isolatedDefaults() throws -> UserDefaults {
        let suite = "SettingsPickerFeatureTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    private func host(_ content: some View, preferences: UserPreferences? = nil) throws -> UIWindow {
        let model = try preferences ?? UserPreferences(defaults: isolatedDefaults())
        let controller = UIHostingController(
            rootView: NavigationStack { content.buttonStyle(HostedSelectionStyle()) }
                .environmentObject(ThemeManager())
                .environmentObject(model)
        )
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 960)
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
        addTeardownBlock { @MainActor in window.isHidden = true }
        return window
    }

    private func controls(in window: UIWindow, minimum: Int) async throws -> [HostedSelectionButton] {
        try await waitUntil {
            window.layoutIfNeeded()
            return self.views(of: HostedSelectionButton.self, in: window).count >= minimum
        }
        return views(of: HostedSelectionButton.self, in: window).sorted { lhs, rhs in
            let left = lhs.convert(lhs.bounds, to: window)
            let right = rhs.convert(rhs.bounds, to: window)
            return abs(left.minY - right.minY) < 2 ? left.minX < right.minX : left.minY < right.minY
        }
    }

    private func views<Control: UIView>(of type: Control.Type, in parent: UIView) -> [Control] {
        let current = (parent as? Control).map { [$0] } ?? []
        return current + parent.subviews.flatMap { views(of: type, in: $0) }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let limit = clock.now.advanced(by: .seconds(4))
        while clock.now < limit {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw URLError(.timedOut)
    }
}

@MainActor
private final class IconSelection {
    var name: String?
    var requests: [String?] = []
    var reply: ((Error?) -> Void)?
    var binding: Binding<String?> { Binding(get: { self.name }, set: { self.name = $0 }) }

    func request(_ name: String?, completion: @escaping (Error?) -> Void) {
        requests.append(name)
        reply = completion
    }
}
