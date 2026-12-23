import XCTest
@testable import EksilikApp

@MainActor
final class ReadingExperienceTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "ReadingExperienceTests"
    private var clock = Date(timeIntervalSince1970: 1_000_000)

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeHistory() -> ReadingHistoryStore {
        ReadingHistoryStore(defaults: defaults) { [unowned self] in clock }
    }

    private func context(_ link: String) throws -> ReadingContext {
        try XCTUnwrap(ReadingContext(request: TopicRequest(link: link)))
    }

    // MARK: - Swipes

    func testSwipesFollowAccountAndOwnershipRules() {
        let swipes = EntrySwipeConfiguration.voting

        XCTAssertEqual(
            swipes.actions(for: .leading, isLoggedIn: true, isOwnEntry: false),
            [.upvote, .downvote]
        )
        XCTAssertTrue(swipes.actions(for: .leading, isLoggedIn: true, isOwnEntry: true).isEmpty)
        XCTAssertEqual(swipes.actions(for: .trailing, isLoggedIn: false, isOwnEntry: false), [.share])
        XCTAssertFalse(swipes.allowsFullSwipe(for: .trailing, isLoggedIn: false, isOwnEntry: false))
    }

    func testBlockingNeverRunsOnAFullSwipeAndDuplicatesCollapse() {
        var swipes = EntrySwipeConfiguration.disabled
        swipes.trailingPrimary = .blockAuthor
        swipes.trailingSecondary = .blockAuthor

        XCTAssertFalse(swipes.allowsFullSwipe(for: .trailing, isLoggedIn: true, isOwnEntry: false))
        XCTAssertEqual(
            swipes.actions(for: .trailing, isLoggedIn: true, isOwnEntry: false),
            [.blockAuthor]
        )
    }

    // MARK: - History

    func testReadTopicsPersistAndCanBeForgotten() throws {
        let history = makeHistory()
        history.recordPosition(page: 4, in: try context("/baslik--12"))

        XCTAssertTrue(makeHistory().isRead(link: "/baska-slug--12?a=popular"))
        XCTAssertFalse(history.isRead(link: "/baslik--13"))
        history.markUnread(link: "/baslik--12")
        XCTAssertFalse(makeHistory().isRead(link: "/baslik--12"))

        history.recordPosition(page: 4, in: try context("/baslik--12"))
        history.clear()
        XCTAssertTrue(makeHistory().records.isEmpty)
    }

    func testResumeOnlyOffersAPageThatStillExistsAhead() throws {
        let history = makeHistory()
        let plain = try context("/baslik--12")
        history.recordPosition(page: 4, in: plain)

        XCTAssertEqual(history.resumePage(in: plain, currentPage: 1, totalPages: 9), 4)
        XCTAssertNil(history.resumePage(in: plain, currentPage: 4, totalPages: 9))
        XCTAssertNil(history.resumePage(in: plain, currentPage: 1, totalPages: 3))
        XCTAssertNil(history.resumePage(
            in: try context("/baslik--12?a=popular"),
            currentPage: 1,
            totalPages: 9
        ))
    }

    func testFilteredPositionsExpireButPlainOnesDoNot() throws {
        let history = makeHistory()
        let plain = try context("/baslik--12")
        let popular = try context("/baslik--12?a=popular")
        history.recordPosition(page: 4, in: plain)
        history.recordPosition(page: 3, in: popular)
        XCTAssertEqual(history.resumePage(in: popular, currentPage: 1, totalPages: 9), 3)

        clock.addTimeInterval(25 * 60 * 60)

        XCTAssertNil(history.resumePage(in: popular, currentPage: 1, totalPages: 9))
        XCTAssertEqual(history.resumePage(in: plain, currentPage: 1, totalPages: 9), 4)
    }

    func testHistoryDropsTheOldestTopicBeyondCapacity() {
        let history = makeHistory()
        for number in 0...ReadingHistoryStore.capacity {
            clock.addTimeInterval(1)
            history.markRead(topicID: String(number))
        }

        XCTAssertEqual(history.records.count, ReadingHistoryStore.capacity)
        XCTAssertNil(history.records["0"])
    }

    // MARK: - Quick actions

    func testQuickActionsOpenExistingFeeds() throws {
        for action in QuickAction.allCases {
            XCTAssertEqual(QuickAction(shortcutType: action.shortcutItem.type), action)
            let router = DeepLinkRouter()
            router.handle(try XCTUnwrap(action.url))
            XCTAssertEqual(router.consumeRoute(), .topicFeed(source: action.rawValue))
        }
        XCTAssertFalse(QuickActionCenter().receive(shortcutType: "bilinmeyen"))
    }

    func testConsumingAQuickActionNotifiesObserversOnlyOnce() {
        let center = QuickActionCenter()
        var changes = 0
        let observer = center.$pendingURL.dropFirst().sink { _ in changes += 1 }
        defer { observer.cancel() }

        XCTAssertTrue(center.receive(shortcutType: QuickAction.debe.shortcutItem.type))
        XCTAssertNotNil(center.consume())
        XCTAssertNil(center.consume())
        XCTAssertEqual(changes, 2)
    }

    // MARK: - Continuous scrolling

    private static func page(_ number: Int, entries: [Int]) -> String {
        let rows = entries.map {
            """
            <li data-author="yazar" data-author-id="3" data-favorite-count="0">
            <div class="content">metin</div><a class="entry-date permalink" href="/entry/\($0)">bugün</a></li>
            """
        }.joined()
        return """
            <h1 id="title" data-title="arşiv" data-slug="arsiv" data-id="1"></h1>
            <ul id="entry-item-list">\(rows)</ul>
            <div class="pager" data-currentpage="\(number)" data-pagecount="3"></div>
            """
    }

    private func makeModel(
        history: ReadingHistoryStore,
        link: String = "/arsiv--1",
        failingPage: Int? = nil
    ) -> EntryListViewModel {
        let session = URLSession(configuration: .ephemeral)
        addTeardownBlock { session.invalidateAndCancel() }
        let first = Self.page(1, entries: [1, 2])
        let second = Self.page(2, entries: [2, 3])
        let third = Self.page(3, entries: [4])
        let client = HTTPClient(session: session) { request in
            let query = request.url?.query ?? ""
            let number = query.contains("p=3") ? 3 : query.contains("p=2") ? 2 : 1
            if number == failingPage { throw URLError(.notConnectedToInternet) }
            let body = [first, second, third][number - 1]
            return BrowserFetchResponse(data: Data(body.utf8), statusCode: 200, headers: [:])
        }
        return EntryListViewModel(
            link: link,
            entryService: EntryService(client: client),
            history: history,
            experience: ReadingExperienceStore(defaults: defaults)
        )
    }

    func testNextPagesAppendWithoutDuplicatesOrResettingTheList() async {
        let history = makeHistory()
        let model = makeModel(history: history)
        await model.loadEntries()
        await model.loadNextPage()
        await model.loadNextPage()
        await model.loadNextPage()

        XCTAssertEqual(model.entries.map(\.id), ["1", "2", "3", "4"])
        XCTAssertEqual(model.appendedPageStarts, ["3": 2, "4": 3])
        XCTAssertEqual(model.firstLoadedPage, 1)
        XCTAssertEqual(model.pagination.currentPage, 3)
        XCTAssertEqual(history.records["1"]?.positions[""]?.page, 3)
        XCTAssertEqual(model.pageJumpCount, 0)

        await model.goToPage(1)
        XCTAssertEqual(model.entries.map(\.id), ["1", "2"])
        XCTAssertTrue(model.appendedPageStarts.isEmpty)
        XCTAssertEqual(model.pageJumpCount, 1)
    }

    func testFailedNextPageKeepsEntriesAndCanBeRetried() async {
        let model = makeModel(history: makeHistory(), failingPage: 2)
        await model.loadEntries()
        await model.loadNextPage()

        XCTAssertTrue(model.nextPageFailed)
        XCTAssertFalse(model.isLoadingNextPage)
        XCTAssertNil(model.error)
        XCTAssertEqual(model.entries.count, 2)
        XCTAssertEqual(model.pagination.currentPage, 1)
    }

    func testResumeOfferSurvivesReopeningUntilItIsAnswered() async {
        let history = makeHistory()
        let earlier = makeModel(history: history)
        await earlier.loadEntries()
        await earlier.goToPage(3)

        let ignored = makeModel(history: history)
        await ignored.loadEntries()
        XCTAssertEqual(ignored.resumePage, 3)

        let resumed = makeModel(history: history)
        await resumed.loadEntries()
        await resumed.resumeReading()
        XCTAssertEqual(resumed.pagination.currentPage, 3)
        XCTAssertNil(resumed.resumePage)

        let dismissed = makeModel(history: history)
        await dismissed.loadEntries()
        dismissed.dismissResume()
        XCTAssertEqual(history.records["1"]?.positions[""]?.page, 1)
    }

    func testScrollingToTheOfferedPageAnswersTheOffer() async throws {
        let history = makeHistory()
        history.recordPosition(page: 2, in: try context("/arsiv--1"))
        let model = makeModel(history: history)
        await model.loadEntries()
        XCTAssertEqual(model.resumePage, 2)

        await model.loadNextPage()
        XCTAssertNil(model.resumePage)
        await model.loadNextPage()
        XCTAssertEqual(history.records["1"]?.positions[""]?.page, 3)
    }

    func testSingleEntryLinksDoNotCountAsReadingTheTopic() async {
        let history = makeHistory()
        let model = makeModel(history: history, link: "entry/1")
        await model.loadEntries()

        XCTAssertFalse(model.entries.isEmpty)
        XCTAssertTrue(history.records.isEmpty)
    }
}

@MainActor
final class ExperiencePresetTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "ExperiencePresetTests"

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testPresetAppliesEverySettingAndUndoRestoresThem() {
        let themeKey = "selectedTheme"
        let savedTheme = UserDefaults.standard.object(forKey: themeKey)
        defer { UserDefaults.standard.set(savedTheme, forKey: themeKey) }
        let experience = ReadingExperienceStore(defaults: defaults)
        let controller = ExperienceSetupController(
            preferences: UserPreferences(defaults: defaults),
            themeManager: ThemeManager(),
            experience: experience
        )
        // A theme this version does not know must survive a round trip.
        controller.themeManager.selectedThemeRaw = 999
        let before = controller.current

        controller.apply(.sukela)

        XCTAssertTrue(controller.isActive(.sukela))
        XCTAssertEqual(controller.themeManager.current, .light)
        XCTAssertEqual(ReadingExperienceStore(defaults: defaults).swipes, .collapsing)
        XCTAssertEqual(ReadingExperienceStore(defaults: defaults).topicListStyle, .striped)
        XCTAssertEqual(Array(controller.preferences.homeTabOrder.prefix(3)), ["popular", "today", "debe"])
        XCTAssertEqual(Set(controller.preferences.homeTabOrder), Set(HomeTabCatalog.defaultOrder))
        XCTAssertEqual(ReadingExperienceStore(defaults: defaults).previousSetup, before)

        controller.undo()

        XCTAssertEqual(controller.current, before)
        XCTAssertNil(ReadingExperienceStore(defaults: defaults).previousSetup)
    }

    func testClientPresetsAreDistinctAndActiveOnlyForThemselves() {
        let themeKey = "selectedTheme"
        let savedTheme = UserDefaults.standard.object(forKey: themeKey)
        defer { UserDefaults.standard.set(savedTheme, forKey: themeKey) }
        let controller = ExperienceSetupController(
            preferences: UserPreferences(defaults: defaults),
            themeManager: ThemeManager(),
            experience: ReadingExperienceStore(defaults: defaults)
        )
        let clients: [ExperiencePreset] = [.eksiApp, .sukela, .eksiDeck]
        for preset in clients {
            controller.apply(preset)
            XCTAssertEqual(clients.filter(controller.isActive), [preset])
        }
    }

    func testSetupSavedBeforeTopicListStylesStillDecodes() throws {
        var setup = ExperienceSetup(
            layout: .reddit,
            navigation: .classicBottom,
            themeRawValue: 4,
            swipes: .voting,
            continuousScrolling: true
        )
        let stored = try JSONEncoder().encode(setup)
        XCTAssertFalse(try XCTUnwrap(String(bytes: stored, encoding: .utf8)).contains("topicList"))
        XCTAssertEqual(try JSONDecoder().decode(ExperienceSetup.self, from: stored), setup)
        setup.topicList = .plain
        XCTAssertNotEqual(try JSONDecoder().decode(ExperienceSetup.self, from: stored), setup)
    }

    func testOneHandedPresetKeepsLayoutAndTheme() {
        let current = ExperienceSetup(
            layout: .terminal,
            navigation: .sidebar,
            themeRawValue: 8,
            swipes: .disabled,
            continuousScrolling: false
        )
        let setup = ExperiencePreset.oneHanded.setup(keeping: current)

        XCTAssertEqual(setup.layout, .terminal)
        XCTAssertEqual(setup.themeRawValue, 8)
        XCTAssertEqual(setup.navigation, .floatingDock)
    }
}
