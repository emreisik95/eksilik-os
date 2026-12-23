import XCTest
@testable import EksilikApp

final class SettingsPresentationPolicyTests: XCTestCase {
    func testSectionsHaveAStableScannableOrder() {
        let sections = SettingsPresentationPolicy.sections(isLoggedIn: false)

        XCTAssertEqual(
            sections.map(\.kind),
            [.appearance, .home, .content, .account, .about, .advanced]
        )
    }

    func testEverySignedOutItemAppearsExactlyOnce() {
        let items = SettingsPresentationPolicy.sections(isLoggedIn: false).flatMap(\.items)

        XCTAssertEqual(items.count, Set(items).count)
        XCTAssertEqual(
            items,
            [
                .experience, .theme, .entryLayout, .fontSize, .readingFont, .filterStyle, .appIcon,
                .homeNavigation, .homeTabs,
                .reading, .offlineLibrary, .blockedTopics,
                .login,
                .feedback, .privacyPolicy, .support,
                .server,
            ]
        )
    }

    func testPrivacyAndSupportAreAlwaysVisible() {
        for isLoggedIn in [false, true] {
            let about = SettingsPresentationPolicy.sections(isLoggedIn: isLoggedIn)
                .first(where: { $0.kind == .about })

            XCTAssertEqual(about?.items, [.feedback, .privacyPolicy, .support])
        }
    }

    func testAccountItemsAdaptToSessionState() {
        let signedOut = SettingsPresentationPolicy.sections(isLoggedIn: false)
            .first(where: { $0.kind == .account })
        let signedIn = SettingsPresentationPolicy.sections(isLoggedIn: true)
            .first(where: { $0.kind == .account })

        XCTAssertEqual(signedOut?.items, [.login])
        XCTAssertEqual(signedIn?.items, [.notifications, .accountPreferences, .trackingAndBlocks, .logout])
    }

    func testFontAdjustmentClampsToSupportedRange() {
        XCTAssertEqual(SettingsPresentationPolicy.adjustedFontSize(10, delta: -1), 10)
        XCTAssertEqual(SettingsPresentationPolicy.adjustedFontSize(15, delta: 1), 16)
        XCTAssertEqual(SettingsPresentationPolicy.adjustedFontSize(24, delta: 1), 24)
    }

    func testSettingsGeometryGrowsWithTheConfiguredFontSizeAndKeepsTapTargets() {
        let base = SettingsPresentationPolicy.layoutMetrics(fontSize: 15)
        let large = SettingsPresentationPolicy.layoutMetrics(fontSize: 24)

        XCTAssertEqual(base.rowMinimumHeight, 62, accuracy: 0.001)
        XCTAssertGreaterThan(large.rowMinimumHeight, base.rowMinimumHeight)
        XCTAssertGreaterThan(large.horizontalPadding, base.horizontalPadding)
        XCTAssertGreaterThan(large.sectionSpacing, base.sectionSpacing)
        XCTAssertGreaterThanOrEqual(large.controlMinimumSize, 44)
    }

    func testSettingsGeometryClampsUntrustedStoredSizes() {
        XCTAssertGreaterThanOrEqual(
            SettingsPresentationPolicy.layoutMetrics(fontSize: -100).scale,
            0.9
        )
        XCTAssertLessThanOrEqual(
            SettingsPresentationPolicy.layoutMetrics(fontSize: 1_000).scale,
            1.45
        )
    }
}
