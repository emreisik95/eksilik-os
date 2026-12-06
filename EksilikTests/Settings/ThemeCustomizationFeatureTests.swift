import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class ThemeCustomizationFeatureTests: XCTestCase {
    func testEachReadingFontCardPersistsItsFontAcrossPreferenceReloads() async throws {
        let defaults = try isolatedDefaults()
        let preferences = UserPreferences(defaults: defaults)
        preferences.selectedFontSize = 19
        let picker = ReadingFontPickerView().buttonStyle(HostedSelectionStyle()).environmentObject(preferences)
        let window = try hostFixtureScreen(picker, width: 390)
        let cards = try await value {
            let all = self.descendants(HostedSelectionButton.self, in: window)
            guard all.count == ReadingFont.allCases.count else { return nil as [HostedSelectionButton]? }
            return all.sorted { $0.convert($0.bounds, to: window).minY < $1.convert($1.bounds, to: window).minY }
        }
        for index in Array(ReadingFont.allCases.indices.dropFirst()) + [0] {
            let font = ReadingFont.allCases[index]
            cards[index].sendActions(for: .touchUpInside)
            XCTAssertEqual(preferences.readingFont, font)
            let reopened = UserPreferences(defaults: defaults)
            XCTAssertEqual(reopened.readingFont, font)
            XCTAssertEqual(reopened.selectedFontSize, 19)
        }
    }

    func testImportRejectsMalformedCodeAndReturnsAnIndependentUncommittedDraft() async throws {
        let defaults = try isolatedDefaults()
        let manager = ThemeManager(defaults: defaults)
        let original = CustomTheme(name: "Boğaz sabahı", baseTheme: .bosphorus, palette: AppTheme.bosphorus.palette)
        manager.saveCustomTheme(original)
        var imports: [CustomTheme] = []
        let screen = ThemeImportView { imports.append($0) }.environmentObject(manager)
        let window = try hostFixtureScreen(screen, width: 390)
        let field = try await value { self.descendants(UITextView.self, in: window).first }
        _ = try await confirmation(in: window, enabled: false)
        enter("eksilik-tema:!!!!", into: field)
        _ = try await confirmation(in: window, enabled: false)
        let invalidStatus = try await fixtureScreenText(window).map(\.text).joined(separator: " ")
        XCTAssertTrue(invalidStatus.contains("bozuk"), invalidStatus)
        XCTAssertTrue(imports.isEmpty)
        enter("  " + ThemeShareCode.encode(original) + "\n", into: field)
        try activate(await confirmation(in: window, enabled: true))
        let received = try await value { imports.first }
        XCTAssertEqual(imports.count, 1)
        XCTAssertNotEqual(received.id, original.id)
        XCTAssertEqual(received.name, original.name)
        XCTAssertEqual(received.baseTheme, original.baseTheme)
        XCTAssertEqual(received.palette, original.palette)
        XCTAssertEqual(ThemeManager(defaults: defaults).customThemes, [original])
    }

    func testEditorKeepsNameAndHexLocalUntilSaveThenRestoresTheSelectedPalette() async throws {
        let defaults = try isolatedDefaults()
        let manager = ThemeManager(defaults: defaults)
        let draft = manager.makeDraft(from: .notebook)
        let screen = ThemeEditorView(theme: draft, isNew: true).environmentObject(manager)
        let window = try hostFixtureScreen(screen, width: 390)
        let name = try await value {
            self.descendants(UITextField.self, in: window).first { $0.placeholder == "tema adı" }
        }
        let hex = try await value {
            self.descendants(UITextField.self, in: window)
                .filter { $0.keyboardType == .asciiCapable }
                .min { $0.convert($0.bounds, to: window).minY < $1.convert($1.bounds, to: window).minY }
        }
        let expectedToken = try XCTUnwrap(ThemeColorToken(hexString: "#336699"))
        XCTAssertEqual(ThemeColorToken(hexString: try XCTUnwrap(hex.text)), draft.palette[.background])
        name.text = "  Kaydedilen defter  "
        name.sendActions(for: .editingChanged)
        hex.text = expectedToken.hexString
        hex.sendActions(for: .editingChanged)
        await Task.yield()
        XCTAssertTrue(manager.customThemes.isEmpty)
        XCTAssertTrue(ThemeManager(defaults: defaults).customThemes.isEmpty)
        try activate(await confirmation(in: window, enabled: true))
        let saved = try await value { manager.customThemes.first }
        var expected = draft
        expected.name = "Kaydedilen defter"
        expected.palette[.background] = expectedToken
        XCTAssertEqual(saved, expected)
        let reopened = ThemeManager(defaults: defaults)
        XCTAssertEqual(reopened.selection, .custom(draft.id))
        XCTAssertEqual(reopened.current, expected.palette)
        XCTAssertEqual(reopened.customThemes, [expected])
    }

    private func enter(_ text: String, into editor: UITextView) {
        editor.text = text
        editor.delegate?.textViewDidChange?(editor)
    }

    private func isolatedDefaults() throws -> UserDefaults {
        let suite = "ThemeCustomizationFeatureTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    private func descendants<T: UIView>(_ type: T.Type, in root: UIView) -> [T] {
        let current = (root as? T).map { [$0] } ?? []
        return current + root.subviews.flatMap { descendants(type, in: $0) }
    }

    private func confirmation(in window: UIWindow, enabled: Bool) async throws -> UIBarButtonItem {
        try await value {
            window.layoutIfNeeded()
            return self.descendants(UINavigationBar.self, in: window)
                .compactMap { $0.topItem?.rightBarButtonItem }
                .first { $0.isEnabled == enabled }
        }
    }

    private func activate(_ item: UIBarButtonItem) throws {
        if let action = item.primaryAction {
            let control = UIControl()
            control.addAction(action, for: .primaryActionTriggered)
            control.sendActions(for: .primaryActionTriggered)
        } else if let selector = item.action {
            XCTAssertTrue(UIApplication.shared.sendAction(selector, to: item.target, from: item, for: nil))
        } else {
            let custom = try XCTUnwrap(item.customView)
            let control = try XCTUnwrap(descendants(UIControl.self, in: custom).first)
            control.sendActions(for: .touchUpInside)
        }
    }

    private func value<T>(_ lookup: () -> T?) async throws -> T {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while ContinuousClock.now < deadline {
            if let found = lookup() { return found }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw URLError(.timedOut)
    }
}
