import SwiftUI
import UIKit
import XCTest
@testable import EksilikApp

@MainActor
final class ThemeEditingScreenTests: XCTestCase {
    private let theme: CustomTheme = {
        var palette = AppTheme.bosphorus.palette
        palette.link = ThemeColorToken(hex: 0xFFAA00)
        return CustomTheme(id: UUID(), name: "gece mavisi", baseTheme: .bosphorus, palette: palette)
    }()

    private func host(
        _ content: some View, manager: ThemeManager? = nil, preferences: UserPreferences? = nil
    ) throws -> UIWindow {
        try hostFixtureScreen(
            content
                .buttonStyle(HostedSelectionStyle())
                .environmentObject(manager ?? ThemeManager(defaults: temporaryDefaults()))
                .environmentObject(preferences ?? UserPreferences(defaults: temporaryDefaults()))
                .transaction { $0.disablesAnimations = true },
            width: 390
        )
    }

    private func type(_ text: String, into field: UITextField) {
        field.text = text
        field.sendActions(for: .editingChanged)
    }

    // MARK: - Editor

    func testEditorOffersTheNameAndEveryColorOfTheTheme() async throws {
        let window = try host(ThemeEditorView(theme: theme, isNew: false))
        try await waitForScreen { hostedViews(of: UITextField.self, in: window).count > ThemeTokenKey.allCases.count }
        let fields = hostedViews(of: UITextField.self, in: window)
        XCTAssertEqual(fields.first?.text, theme.name)
        XCTAssertEqual(fields.dropFirst().map(\.text), ThemeTokenKey.allCases.map { theme.palette[$0].hexString })
    }

    func testEditorWarnsWhenAColorCanNoLongerBeRead() async throws {
        var edited = theme.palette
        edited.link = edited.background
        let before = ThemeContrastPolicy.warnings(for: theme.palette).count
        let after = ThemeContrastPolicy.warnings(for: edited).count
        XCTAssertGreaterThan(after, before)

        let window = try host(ThemeEditorView(theme: theme, isNew: true))
        // The keyboard's notification makes the preview smaller, so the whole contrast section fits.
        NotificationCenter.default.post(name: UIResponder.keyboardWillShowNotification, object: nil)
        func warnings() async throws -> Int {
            try scrollHostedScreen(window, to: 1)
            return try await fixtureScreenText(window).filter { $0.text.contains("okunmasi zor") }.count
        }
        try await waitForScreen { try await warnings() == before }

        let link = 1 + (try XCTUnwrap(ThemeTokenKey.allCases.firstIndex(of: .link)))
        let field = hostedViews(of: UITextField.self, in: window)[link]
        type("#12", into: field)
        try await waitForScreen { try await warnings() == before }
        type(edited.background.hexString, into: field)
        try await waitForScreen("The changed link color is not reported") { try await warnings() == after }
    }

    func testPreviewGivesItsRoomToTheKeyboard() async throws {
        let window = try host(ThemeEditorView(theme: theme, isNew: true))
        try await waitForScreen { !hostedViews(of: UITextField.self, in: window).isEmpty }
        func sectionTop() throws -> CGFloat {
            var view: UIView? = try XCTUnwrap(hostedViews(of: UITextField.self, in: window).first)
            while let current = view, !(current is UIScrollView) { view = current.superview }
            let scroll = try XCTUnwrap(view)
            return scroll.convert(scroll.bounds, to: window).minY
        }
        let top = try sectionTop()
        NotificationCenter.default.post(name: UIResponder.keyboardWillShowNotification, object: nil)
        try await waitForScreen { try sectionTop() < top - 100 }
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        try await waitForScreen { try sectionTop() == top }
    }

    func testHexFieldAppliesOnlyCompleteColorsAndFollowsOtherChanges() async throws {
        let model = TokenModel()
        let window = try host(TokenRow(model: model))
        try await waitForScreen { !hostedViews(of: UITextField.self, in: window).isEmpty }
        let field = try XCTUnwrap(hostedViews(of: UITextField.self, in: window).first)
        XCTAssertEqual(field.text, "#112233")

        type("#FFAA0", into: field)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(model.token, ThemeColorToken(hex: 0x112233))
        type("#FFAA00", into: field)
        try await waitForScreen { model.token == ThemeColorToken(hex: 0xFFAA00) }

        model.token = ThemeColorToken(hex: 0x445566)
        try await waitForScreen { field.text == "#445566" }
    }

    func testPreviewShowsTheThemeAndMarksWhereAColorIsUsed() async throws {
        func picture(of keys: Set<ThemeTokenKey>, _ palette: ThemePalette) async throws -> Data {
            let window = try host(ThemeEditorPreview(
                palette: palette, highlighted: keys, highlightColor: .red, onSelect: { _ in }
            ))
            try await waitForText("pazartesi sendromu", "cay demleme", "ornek yazar", in: window)
            let picture = try hostedPicture(of: window)
            window.isHidden = true
            return picture
        }
        let plain = try await picture(of: [], theme.palette)
        for keys: Set<ThemeTokenKey> in [[.background], [.separator], [.navBar, .label]] {
            let marked = try await picture(of: keys, theme.palette)
            XCTAssertNotEqual(marked, plain, "\(keys) is not marked")
        }
        let other = try await picture(of: [], AppTheme.ice.palette)
        XCTAssertNotEqual(other, plain)
    }

    // MARK: - Import

    func testImportExplainsABadCodeAndPreviewsAGoodOne() async throws {
        let window = try host(ThemeImportView { _ in })
        try await waitForScreen { !hostedViews(of: UITextView.self, in: window).isEmpty }
        let editor = try XCTUnwrap(hostedViews(of: UITextView.self, in: window).first)
        func paste(_ code: String) {
            editor.text = code
            editor.delegate?.textViewDidChange?(editor)
        }
        paste("merhaba")
        try await waitForText("ile baslamali", in: window)
        paste(ThemeShareCode.prefix + "???")
        try await waitForText("kod bozuk", in: window)
        paste(ThemeShareCode.prefix + String(repeating: "A", count: ThemeShareCode.maximumLength))
        // The box grows with the code, so the message is below what fits on the screen.
        try await waitForScreen {
            try scrollHostedScreen(window, to: 1)
            return try await fixtureScreenText(window).contains { $0.text.contains("kod cok uzun") }
        }
        paste(ThemeShareCode.encode(theme))
        try scrollHostedScreen(window, to: 0)
        try await waitForText("gece mavisi", "temel: bosphorus", "devam edince", in: window)

        let clear = try XCTUnwrap(hostedViews(of: HostedSelectionButton.self, in: window)
            .last { $0.convert($0.bounds, to: window).minY > editor.convert(editor.bounds, to: window).maxY })
        clear.sendActions(for: .touchUpInside)
        try await waitForScreen { editor.text.isEmpty }
        let lines = try await fixtureScreenText(window).map(\.text)
        XCTAssertFalse(lines.contains { $0.contains("gece mavisi") }, "\(lines)")
    }

    // MARK: - Pickers

    func testThemeListFollowsTheSavedThemes() async throws {
        let manager = ThemeManager(defaults: try temporaryDefaults())
        manager.saveCustomTheme(theme)
        manager.select(.custom(theme.id))
        let window = try host(ThemePickerView(), manager: manager)
        try await waitForText(
            "kendi temani olustur", "gece mavisi renkleriyle", "kod ile ice aktar", "temel: bosphorus", in: window
        )
        let copy = try XCTUnwrap(manager.duplicateCustomTheme(id: theme.id))
        manager.renameCustomTheme(id: copy.id, to: "sabah mavisi")
        try await waitForText("sabah mavisi", in: window)

        manager.deleteCustomTheme(id: theme.id)
        XCTAssertEqual(manager.selection, .builtIn(.bosphorus))
        try await waitForText("bosphorus renkleriyle", "sabah mavisi", in: window)
        let lines = try await fixtureScreenText(window).map(\.text)
        XCTAssertFalse(lines.contains { $0.contains("gece mavisi") }, "\(lines)")
    }

    func testFontListShowsEveryFontAndMovesItsMark() async throws {
        let preferences = UserPreferences(defaults: try temporaryDefaults())
        let window = try host(ReadingFontPickerView(), preferences: preferences)
        var seen: [String] = []
        for step in 0...4 {
            try scrollHostedScreen(window, to: CGFloat(step) / 4)
            seen += try await fixtureScreenText(window).map(\.text)
        }
        for font in ReadingFont.allCases {
            XCTAssertTrue(seen.contains { $0.contains(font.name) }, "\(font.name) is missing in \(seen)")
        }

        try scrollHostedScreen(window, to: 0)
        let before = try hostedPicture(of: window)
        preferences.readingFont = try XCTUnwrap(ReadingFont.allCases.first { $0 != preferences.readingFont })
        try await waitForScreen { try hostedPicture(of: window) != before }
    }
}

@MainActor
private final class TokenModel: ObservableObject {
    @Published var token = ThemeColorToken(hex: 0x112233)
}

private struct TokenRow: View {
    @ObservedObject var model: TokenModel

    var body: some View {
        ThemeTokenRow(key: .link, token: $model.token, isHighlighted: true, onFocus: {})
    }
}
