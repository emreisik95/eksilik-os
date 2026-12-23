import XCTest
@testable import EksilikApp

final class BlockedTopicStoreTests: XCTestCase {
    private func isolatedDefaults() throws -> UserDefaults {
        let suite = "BlockedTopicStoreTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    func testRuleContracts() {
        func check(_ type: FilterRule.FilterType, _ pattern: String, _ title: String, _ expected: Bool) {
            var rule = FilterRule(id: UUID(), pattern: pattern, type: type, isEnabled: true)
            XCTAssertEqual(rule.matches(title), expected, "\(pattern) × \(title)")
            rule.isEnabled = false
            XCTAssertFalse(rule.matches(title))
        }
        check(.exact, "Söz", "söz", true)
        check(.exact, "söz", "bir söz", false)
        check(.contains, "ÖZ", "📖 sözlük", true)
        check(.contains, "temmuz", "haziran", false)
        check(.regex, "^📖 [a-z]{2}$", "📖 AB", true)
        check(.regex, "^a", "ba", false)
        check(.regex, "[", "anything", false)
    }

    func testCorruptPayloadRecoversLegacyExactlyOnce() throws {
        let defaults = try isolatedDefaults()
        defaults.set(Data([0xff]), forKey: "blockedTopicRules")
        defaults.set(["bir", "iki"], forKey: "blockedTopics")
        let store = BlockedTopicStore(defaults: defaults)
        XCTAssertEqual(store.blockedTopics, ["bir", "iki"])
        XCTAssertEqual(store.rules.map(\.type), [.exact, .exact])
        XCTAssertNil(defaults.object(forKey: "blockedTopics"))
        XCTAssertEqual(BlockedTopicStore(defaults: defaults).rules, store.rules)
    }

    func testToggleUnblockAndDeleteSurviveRelaunch() throws {
        let defaults = try isolatedDefaults()
        let store = BlockedTopicStore(defaults: defaults)
        store.block("bir")
        store.block("bir")
        XCTAssertEqual(store.rules.count, 1)
        let contains = FilterRule(id: UUID(), pattern: "bir", type: .contains, isEnabled: true)
        store.addRule(contains)
        store.toggleRule(id: contains.id)
        store.toggleRule(id: UUID())
        XCTAssertFalse(store.isBlocked("yirmi bir"))
        XCTAssertTrue(store.isBlocked("BIR"))
        store.unblock("bir")
        XCTAssertEqual(store.blockedTopics, [])
        let reopened = BlockedTopicStore(defaults: defaults)
        XCTAssertEqual(reopened.rules.map(\.id), [contains.id])
        reopened.toggleRule(id: contains.id)
        XCTAssertTrue(reopened.isBlocked("yirmi bir"))
        reopened.removeRule(id: contains.id)
        XCTAssertTrue(BlockedTopicStore(defaults: defaults).rules.isEmpty)
    }
}
