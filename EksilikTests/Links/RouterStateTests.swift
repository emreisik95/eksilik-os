import SwiftUI
import XCTest

@testable import EksilikApp

@MainActor
final class RouterStateTests: XCTestCase {
    func testRoutingConsumesOnePendingRouteAndOnlyTabPressesIncrementReselection() throws {
        let router = DeepLinkRouter()
        XCTAssertNil(router.consumeRoute())
        router.selectMainTab(.home)
        XCTAssertEqual(router.homeReselectionToken, 1)
        router.selectMainTab(.search)
        router.selectMainTab(.search)
        XCTAssertEqual(router.homeReselectionToken, 1)
        for (link, target) in [
            ("EKSILIK://ENTRY/0042", Route.entryById(id: "0042")),
            ("eksilik://profile/%C3%A7ay%20oca%C4%9F%C4%B1", .profile(username: "çay ocağı")),
            ("eksilik://feed?unused=x&source=takip", .topicFeed(source: "takip")),
        ] {
            router.selectMainTab(.settings)
            router.handle(try XCTUnwrap(URL(string: link)))
            XCTAssertEqual(router.selectedMainTab, .home)
            XCTAssertEqual(router.homeReselectionToken, 1)
            XCTAssertEqual(router.consumeRoute(), target)
            XCTAssertNil(router.consumeRoute())
        }
        router.selectMainTab(.home)
        XCTAssertEqual(router.homeReselectionToken, 2)
    }

    func testTopicLinksPreserveTheNestedQueryEscapeLevelProducedByTheWidget() throws {
        let router = DeepLinkRouter()
        let topic = "/kitap--12?tag=a%26b&konu=%C3%A7ay"
        var components = URLComponents()
        components.scheme = "eksilik"
        components.host = "topic"
        components.queryItems = [URLQueryItem(name: "link", value: topic)]
        router.handle(try XCTUnwrap(components.url))
        XCTAssertEqual(router.consumeRoute(), .entryList(link: topic, title: ""))
    }

    func testMalformedLinksLeaveCurrentTabAndPendingNavigationAlone() throws {
        let router = DeepLinkRouter()
        router.pendingRoute = .themePicker
        router.selectMainTab(.profile)
        for raw in [
            "https://feed?source=takip", "eksilik://other/x", "eksilik://entry", "eksilik://entry/",
            "eksilik://entry/no-number", "eksilik://entry/x/42", "eksilik://profile/",
            "eksilik://profile/%20",
            "eksilik://profile/name/more", "eksilik://topic", "eksilik://topic?link=",
            "eksilik://feed?source=unknown",
        ] {
            router.handle(try XCTUnwrap(URL(string: raw)))
            XCTAssertEqual(router.selectedMainTab, .profile, raw)
            XCTAssertEqual(router.pendingRoute, .themePicker, raw)
        }
        router.handle(try XCTUnwrap(URL(string: "eksilik://entry/12")))
        router.handle(try XCTUnwrap(URL(string: "eksilik://feed?source=bugun")))
        XCTAssertEqual(router.consumeRoute(), .topicFeed(source: "bugun"))
    }

    func testAppRouterPopsOnlyTheTopRouteAndCanReturnToAnEmptyRoot() {
        let router = AppRouter()
        router.pop()
        XCTAssertTrue(router.path.isEmpty)
        let first = Route.entryById(id: "18")
        let second = Route.profile(username: "okur")
        router.push(first)
        router.push(second)
        XCTAssertEqual(router.path, NavigationPath([first, second]))
        router.pop()
        XCTAssertEqual(router.path, NavigationPath([first]))
        router.push(.blockedTopics)
        router.popToRoot()
        router.popToRoot()
        XCTAssertTrue(router.path.isEmpty)
    }
}
