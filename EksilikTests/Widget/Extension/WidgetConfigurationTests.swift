import AppIntents
import SwiftUI
import WidgetKit
import XCTest

@MainActor
final class WidgetConfigurationTests: XCTestCase {
    func testIntentDeclaresLocalizableRequiredChoicesAndAnOptionalUsername() {
        let intent = EksilikWidgetIntent()
        XCTAssertEqual(String(localized: EksilikWidgetIntent.title), "ek$ilik Widget")
        XCTAssertEqual(String(localized: EksilikWidgetIntent.description.descriptionText),
                       "Ekşi sözlük başlıklarını gösterir.")
        XCTAssertEqual(String(localized: WidgetSource.typeDisplayRepresentation.name), "Kaynak")
        XCTAssertEqual(String(localized: WidgetTheme.typeDisplayRepresentation.name), "Tema")
        XCTAssertEqual(String(localized: intent.$source.title), "Kaynak")
        XCTAssertEqual(String(localized: intent.$theme.title), "Tema")
        XCTAssertEqual(String(localized: intent.$username.title), "Kullanıcı (son entry'leri)")
        XCTAssertEqual(intent.$source.defaultValue, .gundem)
        XCTAssertEqual(intent.$theme.defaultValue, .dark)
        XCTAssertFalse(intent.$source.isOptional)
        XCTAssertFalse(intent.$theme.isOptional)
        XCTAssertTrue(intent.$username.isOptional)
        XCTAssertNil(intent.username)
        XCTAssertEqual(WidgetSource.caseDisplayRepresentations.mapValues { String(localized: $0.title) }, [
            .gundem: "gündem", .bugun: "bugün", .following: "takip ettiklerim", .debe: "debe",
            .caylaklar: "çaylaklar", .user: "kullanıcı entry'leri",
        ])
        XCTAssertEqual(WidgetTheme.caseDisplayRepresentations.mapValues { String(localized: $0.title) }, [
            .app: "uygulama teması", .dark: "dark", .light: "light",
            .classic: "oldschool", .twitter: "x", .oled: "oled",
        ])
    }

    func testWidgetConfigurationsOfferTheDesignedFamilies() {
        XCTAssertEqual(EksilikWidget.families, [.systemSmall, .systemMedium, .systemLarge])
        XCTAssertEqual(EksilikQuickAccessWidget.families, [.systemSmall, .systemMedium])
        for families in [
            EksilikTabsWidget.families, EksilikDebeWidget.families, EksilikHistoryWidget.families,
            EksilikReadingListWidget.families, EksilikPulseWidget.families,
        ] {
            XCTAssertEqual(families, [.systemMedium, .systemLarge])
        }
        XCTAssertEqual(EksilikRandomWidget.families, [.systemSmall, .systemMedium])
        XCTAssertEqual(EksilikLockWidget.families, [.accessoryRectangular, .accessoryCircular, .accessoryInline])
        let kinds = [
            EksilikWidget().kind, EksilikQuickAccessWidget().kind, EksilikTabsWidget().kind,
            EksilikDebeWidget().kind, EksilikHistoryWidget().kind, EksilikRandomWidget().kind,
            EksilikReadingListWidget().kind, EksilikPulseWidget().kind, EksilikLockWidget().kind,
        ]
        XCTAssertEqual(Set(kinds).count, 9)
        // WidgetKit exposes the configurations as opaque types; only the feed is configurable by intent.
        XCTAssertNotEqual(ObjectIdentifier(type(of: EksilikWidget().body)),
                          ObjectIdentifier(type(of: EksilikQuickAccessWidget().body)))
    }

    func testDefaultProviderTransportReadsADataURLAndClockUsesTheCurrentTime() async throws {
        let provider = TopicsProvider()
        let url = try XCTUnwrap(URL(string: "data:text/plain,Widget%20fixture"))
        let (data, response) = try await provider.services.load(URLRequest(url: url))
        XCTAssertEqual(String(data: data, encoding: .utf8), "Widget fixture")
        XCTAssertEqual(response.url, url)
        let start = Date()
        let feedTime = provider.services.now()
        let shortcut = QuickAccessProvider().entry
        XCTAssertGreaterThanOrEqual(feedTime, start)
        XCTAssertLessThanOrEqual(feedTime, Date())
        XCTAssertGreaterThanOrEqual(shortcut.date, start)
        XCTAssertLessThanOrEqual(shortcut.date, Date())
    }

    func testSharedStoreCanReadAnAppGroupSnapshotWrittenByTheContainingApp() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: WidgetSnapshotStore.appGroupID))
        let key = "widget.feed.user"
        let original = defaults.object(forKey: key)
        defer {
            if let original { defaults.set(original, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        let item = WidgetFeedItem(title: "Shared fixture", subtitle: nil, metadata: nil, link: "/fixture--42")
        let snapshot = WidgetFeedSnapshot(source: .user, items: [item], updatedAt: Date(timeIntervalSince1970: 42))
        WidgetSnapshotStore(defaults: defaults).save(snapshot)
        XCTAssertEqual(WidgetSnapshotStore.shared.load(source: .user), snapshot)
        XCTAssertEqual(WidgetSnapshotStore.appGroupID, "group.emre.isik.Eksilik")
    }
}
