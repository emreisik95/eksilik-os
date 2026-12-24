import SwiftUI
import XCTest
@testable import EksilikApp

@MainActor
final class SettingsRowScreenTests: XCTestCase {
    func testAlertsRowSaysThatNotificationsCanBeLate() async throws {
        let window = try hostFixtureScreen(UnreadAlertsRow(), width: 390)
        try await waitForText("olay ve mesaj bildirimleri", "biraz gec", in: window)
        let toggle = try XCTUnwrap(hostedViews(of: UISwitch.self, in: window).first)
        XCTAssertEqual(toggle.isOn, UnreadMonitor.shared.alertsEnabled)
    }

    func testRelationsRowNamesItsThreeLists() async throws {
        let window = try hostFixtureScreen(RelationListsSettingsRow(), width: 390)
        try await waitForText("takip ve engellenmisler", "takip ettiklerin", in: window)
    }
}
