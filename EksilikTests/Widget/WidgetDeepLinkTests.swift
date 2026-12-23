import XCTest
@testable import EksilikApp

@MainActor
final class WidgetDeepLinkTests: XCTestCase {
    func testInstalledAppEmbedsAnExecutableWidgetKitExtension() throws {
        let widget = try installedWidget()
        let manifest = try XCTUnwrap(widget.infoDictionary?["NSExtension"] as? [String: Any])
        XCTAssertEqual(manifest["NSExtensionPointIdentifier"] as? String, "com.apple.widgetkit-extension")
        let executable = try XCTUnwrap(widget.executableURL)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: executable.path))
    }

    func testInstalledExtensionContainsTheSourceAndThemePickersAndOptionalUsername() throws {
        let widget = try installedWidget()
        let url = try XCTUnwrap(widget.url(forResource: "extract", withExtension: "actionsdata",
                                           subdirectory: "Metadata.appintents"))
        let catalog = try JSONDecoder().decode(WidgetIntentCatalog.self, from: Data(contentsOf: url))
        let intent = try XCTUnwrap(catalog.actions["EksilikWidgetIntent"])
        XCTAssertEqual(intent.parameters.map(\.name), ["source", "theme", "username"])
        XCTAssertEqual(intent.parameters.map(\.isOptional), [false, false, true])
        let pickers = Dictionary(uniqueKeysWithValues: catalog.enums.map { picker in
            (picker.identifier, Set(picker.cases.map(\.identifier)))
        })
        XCTAssertEqual(pickers["WidgetSource"], ["gundem", "bugun", "following", "debe", "caylaklar", "user"])
        XCTAssertEqual(pickers["WidgetTheme"], ["app", "dark", "light", "classic", "twitter", "oled"])
    }

    private func installedWidget() throws -> Bundle {
        let directory = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let bundles = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        ).compactMap(Bundle.init(url:))
        return try XCTUnwrap(bundles.first { $0.bundleIdentifier == "emre.isik.Eksilik.widget" })
    }

    func testQuickAccessSourcesOpenNativeFeeds() throws {
        let expectations: [(String, Route)] = [
            ("gundem", .topicFeed(source: "gundem")),
            ("bugun", .topicFeed(source: "bugun")),
            ("takip", .topicFeed(source: "takip")),
            ("debe", .topicFeed(source: "debe")),
        ]

        for (source, route) in expectations {
            let router = DeepLinkRouter()
            let url = try XCTUnwrap(URL(string: "eksilik://feed?source=\(source)"))

            router.handle(url)

            XCTAssertEqual(router.consumeRoute(), route)
        }
    }

    func testReadingListLinksOpenTheLibraryOrOneSavedTopic() throws {
        for (link, route) in [
            ("eksilik://offline", Route.offlineLibrary),
            ("eksilik://offline/00000000000000af", .offlineTopic(id: "00000000000000af", title: "")),
            ("eksilik://offline/../baska", nil),
            ("eksilik://offline/ab/cd", nil),
        ] {
            let router = DeepLinkRouter()
            router.handle(try XCTUnwrap(URL(string: link)))
            XCTAssertEqual(router.consumeRoute(), route, link)
        }
    }

    func testFeedButtonsRunInsideTheAppAndReachTheRootView() async throws {
        _ = QuickActionCenter.shared.consume()
        _ = try await OpenFeedIntent(source: "debe").perform()
        XCTAssertEqual(QuickActionCenter.shared.consume()?.absoluteString, "eksilik://feed?source=debe")
        XCTAssertTrue(OpenFeedIntent.openAppWhenRun)
    }

    func testUnknownQuickAccessSourceIsIgnored() throws {
        let router = DeepLinkRouter()

        router.handle(try XCTUnwrap(URL(string: "eksilik://feed?source=bilinmeyen")))

        XCTAssertNil(router.consumeRoute())
    }

    func testQuickAccessDeepLinkSelectsHomeBeforeOpeningItsRoute() throws {
        let router = DeepLinkRouter()
        router.selectedMainTab = .settings

        router.handle(try XCTUnwrap(URL(string: "eksilik://feed?source=gundem")))

        XCTAssertEqual(router.selectedMainTab, .home)
        XCTAssertEqual(router.consumeRoute(), .topicFeed(source: "gundem"))
    }
}

private struct WidgetIntentCatalog: Decodable {
    struct Intent: Decodable { let parameters: [Parameter] }
    struct Parameter: Decodable {
        let name: String
        let isOptional: Bool
    }

    struct Picker: Decodable {
        let identifier: String
        let cases: [Option]
    }
    struct Option: Decodable { let identifier: String }

    let actions: [String: Intent]
    let enums: [Picker]
}
