import Foundation // swiftlint:disable file_length

// swiftlint:disable:next type_body_length
private struct Harness {
    private(set) var failures: [String] = []
    private(set) var checks = 0

    mutating func expect(
        _ condition: @autoclosure () -> Bool,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        checks += 1
        if !condition() {
            failures.append("\(file):\(line): \(message)")
        }
    }

    mutating func runBaselineParserChecks() {
        let pagination = PaginationParser.parse(
            html: #"<div class="pager" data-currentpage="3" data-pagecount="10"></div>"#
        )
        expect(pagination.currentPage == 3, "pagination should parse current page")
        expect(pagination.totalPages == 10, "pagination should parse total pages")
        expect(pagination.hasNextPage, "page 3 of 10 should have a next page")
        expect(pagination.hasPreviousPage, "page 3 of 10 should have a previous page")

        let topicHTML = """
        <ul class="topic-list partial mobile">
            <li><a href="/test-baslik--12345">test baslik<small>42</small></a></li>
            <li><a href="/diger-baslik--67890">diger baslik<small>7</small></a></li>
        </ul>
        """
        let topics = TopicListParser.parse(html: topicHTML)
        expect(topics.count == 2, "topic list should parse both topics")
        expect(topics.first?.title == "test baslik", "topic title should exclude entry count")
        expect(topics.first?.entryCount == "42", "topic entry count should be preserved")

        let authHTML = """
        <li class="buddy mobile-only"><a href="/biri/testuser">testuser</a></li>
        <li class="not-mobile"><a title="testuser">testuser</a></li>
        <li class="messages mobile-only"><a><svg class="green"></svg></a></li>
        """
        let auth = AuthParser.parseAuthState(html: authHTML)
        expect(auth.isLoggedIn, "buddy navigation should indicate a logged-in session")
        expect(auth.username == "testuser", "username should be parsed")
        expect(auth.hasUnreadMessages, "green message icon should indicate unread messages")
        expect(!auth.isIndeterminate, "recognized auth navigation should be determinate")
        expect(
            LoginFlowPolicy.completion(
                for: URL(string: "https://eksisozluk.com/giris")!,
                html: authHTML
            ) == .authenticated(username: "testuser"),
            "an authenticated login page should complete without a root redirect"
        )
        expect(
            LoginFlowPolicy.completion(
                for: URL(string: "https://eksisozluk.com/giris")!,
                html: #"<nav><a class="profile" href="/biri/sherlockun-besinci-sezonu" title="sherlockun besinci sezonu">hesabım</a></nav>"#
            ) == .authenticated(username: "sherlockun besinci sezonu"),
            "an existing session should resolve its username without legacy buddy markup"
        )
        expect(
            LoginFlowPolicy.shouldRecoverUsername(
                for: .authenticated(username: nil),
                currentURL: URL(string: "https://eksisozluk.com/giris")!,
                hasAuthCookie: true,
                hasAttemptedRecovery: false
            ),
            "a cookie-backed login without a username should recover once from the root page"
        )

        let indeterminateAuth = AuthParser.parseAuthState(html: "<main>entry content</main>")
        expect(indeterminateAuth.isIndeterminate, "pages without auth navigation should not force logout")
        expect(
            LoginFlowPolicy.isSuccessfulReturnURL(URL(string: "https://eksisozluk.com/?returnUrl=%2F")!),
            "login return URLs with a root path should be recognized"
        )
        expect(
            !LoginFlowPolicy.isSuccessfulReturnURL(URL(string: "https://eksisozluk.com/giris")!),
            "the login form itself should not be treated as a successful login"
        )
        let authCookie = HTTPCookie(properties: [
            .domain: ".eksisozluk.com",
            .path: "/",
            .name: ".AspNetCore.Cookies",
            .value: "session-token",
        ])!
        expect(LoginFlowPolicy.hasAuthCookie(in: [authCookie]), "login success should require an auth cookie")

        let entryHTML = """
        <h1 id="title" data-title="test" data-slug="test" data-id="1"></h1>
        <ul id="entry-item-list">
            <li data-favorite-count="5" data-isfavorite="true" data-author="yazar1" data-author-id="100"></li>
        </ul>
        <div class="content"><p>entry content</p></div>
        <a class="entry-date permalink" href="/entry/999">01.01.2024</a>
        <a id="track-topic-link" data-tracked="1"></a>
        """
        let entryPage = EntryPageParser.parse(html: entryHTML, currentUsername: nil)
        expect(entryPage.entries.count == 1, "entry page should parse one entry")
        expect(entryPage.entries.first?.id == "999", "entry ID should come from permalink")
        expect(entryPage.entries.first?.author.nick == "yazar1", "entry author should be parsed")
        expect(entryPage.isTracked, "topic tracking state should be parsed")
    }

    mutating func runWebBootstrapChecks() {
        expect(
            !WebBootstrapPolicy.shouldComplete(
                statusCode: 403,
                headers: ["cf-mitigated": "challenge"],
                title: "ekşi sözlük - lütfen bekleyiniz",
                html: #"<html><script src="/cdn-cgi/challenge-platform/h/g/orchestrate/chl_page/v1"></script></html>"#
            ),
            "the localized Cloudflare page should keep the browser challenge running"
        )
        expect(
            !WebBootstrapPolicy.shouldComplete(
                statusCode: 200,
                headers: ["CF-Mitigated": "Challenge"],
                title: "ekşi sözlük",
                html: "<html><body>challenge</body></html>"
            ),
            "Cloudflare response headers should be matched case-insensitively"
        )
        expect(
            !WebBootstrapPolicy.shouldComplete(
                statusCode: 200,
                headers: [:],
                title: "ekşi sözlük",
                html: "<html><script>window._cf_chl_opt = { cType: 'non-interactive' };</script></html>"
            ),
            "challenge DOM markers should prevent a false bootstrap success"
        )
        expect(
            WebBootstrapPolicy.shouldComplete(
                statusCode: 200,
                headers: ["content-type": "text/html; charset=utf-8"],
                title: "ekşi sözlük - kutsal bilgi kaynağı",
                html: "<html><body><ul class='topic-list'><li>gündem</li></ul></body></html>"
            ),
            "a successful site document should complete bootstrap"
        )
    }

    mutating func runBrowserFetchTransportChecks() {
        var request = URLRequest(url: URL(string: "https://eksisozluk.com/entry/ekle")!)
        request.httpMethod = "POST"
        request.httpBody = Data("content=merhaba".utf8)
        request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        request.setValue(
            "application/x-www-form-urlencoded; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        request.setValue("fake-browser", forHTTPHeaderField: "User-Agent")
        request.setValue("gzip, br", forHTTPHeaderField: "Accept-Encoding")
        guard let payload = try? BrowserFetchRequest(request: request) else {
            expect(false, "browser fetch should accept a valid form request")
            return
        }
        expect(payload.method == "POST", "browser fetch should preserve the HTTP method")
        expect(payload.body == "content=merhaba", "browser fetch should preserve the request body")
        expect(
            payload.headers["X-Requested-With"] == "XMLHttpRequest",
            "browser fetch should preserve application-owned headers"
        )
        expect(payload.headers["User-Agent"] == nil, "WebKit should own its User-Agent header")
        expect(payload.headers["Accept-Encoding"] == nil, "WebKit should own content encoding negotiation")

        guard let response = try? BrowserFetchResponse.decode([
            "status": NSNumber(value: 403),
            "headers": ["CF-Mitigated": "Challenge"],
            "body": "<html><script>window._cf_chl_opt = {};</script></html>",
        ]) else {
            expect(false, "browser fetch should decode a valid WebKit response")
            return
        }
        expect(response.statusCode == 403, "browser fetch should decode WebKit status values")
        expect(response.isCloudflareChallenge, "browser fetch should identify challenged responses")
        expect(
            BrowserFetchRequest.javaScript.contains("credentials: 'include'"),
            "browser fetch should use cookies from the verified WebKit session"
        )
        expect(
            BrowserFetchRequest.javaScript.contains("response.headers.forEach"),
            "browser fetch should return response headers for challenge detection"
        )
        expect(
            !BrowserFetchRequest.javaScript.contains("const request ="),
            "browser fetch should not redeclare WebKit's injected request argument"
        )
    }

    // swiftlint:disable:next function_body_length
    mutating func runTopicRequestChecks() {
        let today = TopicRequest(link: "/ornek-baslik--42?day=2026-07-16")
        expect(
            today.settingPage(8).pathAndQuery == "ornek-baslik--42?day=2026-07-16&p=8",
            "changing page should preserve today's entry scope"
        )

        let nice = TopicRequest(link: "/ornek-baslik--42?a=nice&period=week&p=2")
        expect(
            nice.settingPage(9).pathAndQuery == "ornek-baslik--42?a=nice&period=week&p=9",
            "changing page should preserve the selected nice period"
        )

        let duplicatePage = TopicRequest(link: "/ornek?p=1&a=search&author=test&p=3")
            .settingPage(4)
            .pathAndQuery
        expect(
            duplicatePage.components(separatedBy: "p=").count - 1 == 1,
            "changing page should remove duplicate page query items"
        )
        expect(duplicatePage.contains("a=search"), "changing page should preserve the search mode")
        expect(duplicatePage.contains("author=test"), "changing page should preserve the author")

        let absolute = TopicRequest(link: "https://eksisozluk.com/ornek--42?a=find&keywords=swift")
        expect(
            absolute.pathAndQuery == "ornek--42?a=find&keywords=swift",
            "absolute links should normalize to a relative request"
        )

        let encoded = today.applying(filter: .author("a&b"))
        expect(
            encoded.pathAndQuery == "ornek-baslik--42?a=search&author=a%26b",
            "filter values should be percent encoded as one query value"
        )

        expect(
            EksiEndpoint.popularPage(page: 3).path == "/basliklar/gundem?p=3",
            "agenda pagination should request the selected page"
        )
        expect(
            EksiEndpoint.trackTopic(id: "42").path == "/baslik/takip-et/42",
            "tracking a topic should target its topic ID"
        )
        expect(EksiEndpoint.trackTopic(id: "42").method == .post, "topic tracking should use POST")
        expect(
            EksiEndpoint.untrackTopic(id: "42").path == "/baslik/takip-etme/42",
            "untracking a topic should target its topic ID"
        )
        let canonicalPage = TopicRequest(link: "/eski-baslik--42?a=popular")
            .replacingTopic(slug: "yeni-baslik", id: "42")
            .settingPage(105)
        expect(
            canonicalPage.pathAndQuery == "yeni-baslik--42?a=popular&p=105",
            "canonical topic replacement should preserve the topic ID, filter, and requested page"
        )
        let eksiSeyler = TopicRequest(link: "/ornek--42?a=eksiseyler&p=3")
        expect(
            eksiSeyler.entryFilter == .eksiseyler,
            "incoming Ekşi Şeyler links should activate the matching filter"
        )
        expect(
            eksiSeyler.replacingTopic(slug: "yeni-ornek", id: "42").settingPage(8).pathAndQuery
                == "yeni-ornek--42?a=eksiseyler&p=8",
            "Ekşi Şeyler scope should survive canonical replacement and direct page jumps"
        )
        expect(
            EntryFilterTransitionPolicy.shouldResetContent(from: .none, to: .eksiseyler),
            "changing to Ekşi Şeyler should clear entries from the previous scope"
        )
        expect(
            !EntryFilterTransitionPolicy.shouldResetContent(from: .eksiseyler, to: .eksiseyler),
            "reloading the same filter should not discard visible content"
        )
        expect(
            EntryFilterPresentation.emptyMessage(for: .eksiseyler)
                == "bu başlık ekşi şeyler'de yer almıyor",
            "Ekşi Şeyler should explain a scoped empty result"
        )
    }

    mutating func runMainTabChecks() {
        expect(
            MainTab.allCases == [.home, .search, .events, .profile, .settings],
            "the olay tab should remain in the primary tab bar"
        )
        expect(MainTab.events.title == "olay", "the events tab should keep its olay label")
        expect(
            !MainTab.allCases.map(\.rawValue).contains("offline"),
            "offline reading should not replace a primary tab"
        )
    }

    mutating func runStableLoadingChecks() {
        let firstPass = (0..<24).map(SkeletonLayout.topicTitleFraction(row:))
        let secondPass = (0..<24).map(SkeletonLayout.topicTitleFraction(row:))
        expect(firstPass == secondPass, "skeleton widths should stay stable across renders")
        expect(
            firstPass.allSatisfy { (0.45...0.90).contains($0) },
            "topic skeleton widths should remain within the intended layout"
        )
        let tallScreenRows = SkeletonLayout.rowCount(
            viewportHeight: 874,
            reservedHeight: 184,
            estimatedRowHeight: 92,
            minimumRows: 5
        )
        expect(tallScreenRows >= 9, "skeletons should add enough rows to cover a tall phone")
        expect(
            Double(tallScreenRows) * 92 >= 874 - 184,
            "calculated skeleton rows should cover the remaining viewport"
        )
        expect(
            SkeletonLayout.rowCount(
                viewportHeight: 320,
                reservedHeight: 200,
                estimatedRowHeight: 100,
                minimumRows: 5
            ) == 5,
            "short viewports should keep the intended minimum placeholder count"
        )
        expect(
            abs(SkeletonMotionPolicy.opacity(elapsed: 0.85, reduceMotion: false) - 0.48) < 0.001,
            "skeletons should pulse through opacity without a layout animation"
        )
        expect(
            SkeletonMotionPolicy.opacity(elapsed: 0.85, reduceMotion: true) == 1,
            "skeleton motion should stop when Reduce Motion is enabled"
        )

        let existing = [
            Topic(id: "1", title: "bir", slug: "bir", entryCount: "1", link: "/bir"),
            Topic(id: "2", title: "iki", slug: "iki", entryCount: "2", link: "/iki"),
        ]
        let incoming = [
            Topic(id: "2", title: "iki", slug: "iki", entryCount: "2", link: "/iki"),
            Topic(id: "3", title: "uc", slug: "uc", entryCount: "3", link: "/uc"),
        ]
        let merged = TopicPageMerger.merge(existing: existing, incoming: incoming)
        expect(merged.map(\.id) == ["1", "2", "3"], "page append should keep order and remove duplicate topics")
    }

    mutating func runEntryLayoutStyleChecks() {
        expect(EntryLayoutStyle.allCases.count == 11, "settings should expose exactly eleven entry layouts")
        expect(
            Set(EntryLayoutStyle.allCases.map(\.rawValue)).count == EntryLayoutStyle.allCases.count,
            "each entry layout should have a stable unique storage value"
        )
        expect(
            Set(EntryLayoutStyle.allCases.map(\.family)).count == EntryLayoutStyle.allCases.count,
            "each entry layout should select a genuinely different rendering family"
        )
        expect(
            EntryLayoutStyle.resolve(storedValue: nil) == .classic,
            "a missing entry layout preference should use the classic layout"
        )
        expect(
            EntryLayoutStyle.resolve(storedValue: "future-layout") == .classic,
            "an unknown entry layout preference should safely use the classic layout"
        )
        expect(
            EntryLayoutStyle.resolve(storedValue: EntryLayoutStyle.xFeed.rawValue) == .xFeed,
            "a stored entry layout should round-trip"
        )
    }

    mutating func runEntryLayoutMigrationChecks() {
        expect(
            EntryLayoutStyle.resolve(storedValue: "compact") == .xFeed,
            "the old compact preference should migrate to the X layout"
        )
        expect(
            EntryLayoutStyle.resolve(storedValue: "card") == .linkedIn,
            "the old card preference should migrate to the LinkedIn layout"
        )
        expect(
            EntryLayoutStyle.resolve(storedValue: "authorFirst") == .instagram,
            "the old author-first preference should migrate to the Instagram layout"
        )
        expect(
            EntryLayoutStyle.resolve(storedValue: "metadataFirst") == .terminal,
            "the old metadata-first preference should migrate to the terminal layout"
        )
        expect(
            EntryLayoutStyle.resolve(storedValue: "comfortable") == .reader,
            "the old comfortable preference should migrate to the reader layout"
        )
        expect(
            EntryLayoutStyle.resolve(storedValue: "focus") == .reader,
            "the old focus preference should migrate to the reader layout"
        )
        expect(
            !EntryLayoutStyle.minimal.presentation.showsAvatar,
            "the minimal layout should remove the author avatar"
        )
    }

    mutating func runEntryRenderingChecks() {
        expect(
            EntryRowRenderingPolicy.style(preferred: .classic, override: .reddit) == .reddit,
            "a preview override should select the requested production renderer"
        )
        expect(
            EntryRowRenderingPolicy.style(preferred: .instagram, override: nil) == .instagram,
            "normal rows should keep the user's selected renderer"
        )
        let baseMetrics = EntryLayoutMetrics(
            fontSize: 15,
            presentation: EntryLayoutStyle.classic.presentation
        )
        let largeMetrics = EntryLayoutMetrics(
            fontSize: 24,
            presentation: EntryLayoutStyle.classic.presentation
        )
        expect(
            largeMetrics.horizontalPadding > baseMetrics.horizontalPadding
                && largeMetrics.contentSpacing > baseMetrics.contentSpacing,
            "entry geometry should grow with the configured font size"
        )
        expect(
            largeMetrics.minimumActionTarget >= 44,
            "adaptive entry controls should preserve a 44-point tap target"
        )
        let firstPageIdentity = EntryListContentIdentity(layout: .classic, page: 1, filter: .none)
        expect(
            firstPageIdentity != EntryListContentIdentity(layout: .classic, page: 2, filter: .none),
            "a newly loaded page should receive a fresh list identity and start at the top"
        )
    }

    // swiftlint:disable:next function_body_length
    mutating func runHomeNavigationChecks() {
        expect(
            HomeNavigationStyle.allCases.count == 6,
            "settings should expose six genuinely different home navigation styles"
        )
        expect(
            Set(HomeNavigationStyle.allCases.map(\.rawValue)).count == HomeNavigationStyle.allCases.count,
            "home navigation styles should have unique stable storage values"
        )
        expect(
            HomeNavigationStyle.resolve(storedValue: nil, legacyPosition: nil) == .floatingDock,
            "fresh installs should use the floating dock"
        )
        expect(
            HomeNavigationStyle.resolve(storedValue: nil, legacyPosition: "bottom") == .classicBottom,
            "the legacy bottom preference should migrate to the classic bottom bar"
        )
        expect(
            HomeNavigationStyle.resolve(storedValue: nil, legacyPosition: "top") == .topRail,
            "the legacy top preference should migrate to the top rail"
        )
        expect(
            HomeNavigationStyle.resolve(storedValue: "future-navigation", legacyPosition: "bottom") == .floatingDock,
            "unknown new navigation values should use the safe modern default"
        )

        let defaultIDs = HomeTabCatalog.defaultOrder
        expect(defaultIDs.count == 11, "the home tab catalog should include every supported content destination")
        expect(
            Array(defaultIDs.prefix(2)) == ["eksiSeyler", "popular"],
            "Ekşi Şeyler should appear before Gündem in the default order"
        )
        expect(
            HomeTabCatalog.initialID == "popular",
            "Gündem should remain the initial home selection"
        )
        expect(
            MainTabReselectionPolicy.shouldResetHome(current: .home, selection: .home),
            "reselecting the active Home tab should request a Gündem reset"
        )
        expect(
            !MainTabReselectionPolicy.shouldResetHome(current: .search, selection: .home),
            "opening Home from another tab should not masquerade as a reselection"
        )
        expect(Set(defaultIDs).count == defaultIDs.count, "home tab identifiers should be unique")

        let normalized = HomeTabCatalog.normalizedOrder(["today", "future", "today"])
        expect(normalized.first == "today", "a stored custom tab should keep its leading position")
        expect(!normalized.contains("future"), "unknown stored tabs should be removed")
        expect(Set(normalized) == Set(defaultIDs), "missing known tabs should be appended during migration")

        let legacyVisible = defaultIDs.filter { !["eksiSeyler", "basiboslar"].contains($0) }
        expect(
            HomeTabCatalog.migratedVisibility(legacyVisible) == legacyVisible + ["eksiSeyler"],
            "users who showed every former tab should see the newly added Ekşi Şeyler destination"
        )

        let previousDefaultOrder = [
            "popular", "today", "debe", "eksiSeyler", "todayInHistory",
            "latest", "following", "kenar", "caylaklar", "cop",
        ]
        expect(
            HomeTabCatalog.migratedOrder(previousDefaultOrder) == defaultIDs,
            "the former untouched default order should migrate to the new Şeyler-first order"
        )
        expect(
            HomeTabCatalog.migratedOrder(["today", "popular"]).prefix(2) == ["today", "popular"],
            "a deliberately customized order should remain customized"
        )
        expect(
            HomeTabCatalog.migratedVisibility(["popular", "today"]) == ["popular", "today"],
            "a deliberately reduced visible-tab selection should stay reduced"
        )

        expect(
            HomeTabCatalog.placingSeylerBeforeGundem(["today", "popular", "debe", "eksiSeyler"]).prefix(4)
                == ["today", "eksiSeyler", "popular", "debe"],
            "a customized order should get Şeyler right before Gündem and keep everything else in place"
        )
        expect(
            HomeTabCatalog.placingSeylerBeforeGundem(defaultIDs) == defaultIDs,
            "the default order already has Şeyler right before Gündem"
        )
        expect(
            HomeTabCatalog.placingSeylerBeforeGundem(["popular"]).prefix(2) == ["eksiSeyler", "popular"],
            "an order without Şeyler should gain it before Gündem"
        )
        expect(
            HomeTabCatalog.revealingSeyler(["today", "popular"]) == ["today", "popular", "eksiSeyler"]
                && HomeTabCatalog.revealingSeyler([]) == []
                && HomeTabCatalog.revealingSeyler(["eksiSeyler"]) == ["eksiSeyler"],
            "a reduced selection from before the move should show Şeyler; an empty one already shows all"
        )
        let placedTabs = HomeTabCatalog.availableTabs(
            order: HomeTabCatalog.placingSeylerBeforeGundem(["today", "popular"]),
            visible: [],
            isLoggedIn: false
        ).map(\.id)
        expect(
            HomeNavigationPolicy.adjacentTabID(in: placedTabs, selected: "popular", step: -1) == "eksiSeyler",
            "one swipe from Gündem should open Şeyler"
        )

        let moved = HomeTabCatalog.moving(
            defaultIDs,
            fromOffsets: IndexSet(integer: 0),
            toOffset: 3
        )
        expect(
            Array(moved.prefix(3)) == ["popular", "today", "eksiSeyler"],
            "dragging the first tab after the third should preserve SwiftUI move semantics"
        )

        let loggedOutTabs = HomeTabCatalog.availableTabs(
            order: ["latest", "today", "popular"],
            visible: ["latest", "today", "popular"],
            isLoggedIn: false
        )
        expect(
            Array(loggedOutTabs.map(\.id).prefix(2)) == ["today", "popular"],
            "logged-out navigation should hide account-only tabs without losing the custom order"
        )
        expect(
            HomeTabCatalog.availableTabs(
                order: defaultIDs,
                visible: ["following"],
                isLoggedIn: false
            ).map(\.id) == ["popular"],
            "an unavailable visible selection should fall back to a usable public tab"
        )

        let swipeIDs = ["popular", "today", "debe"]
        expect(
            HomeNavigationPolicy.adjacentTabID(in: swipeIDs, selected: "popular", step: 1) == "today",
            "a left swipe should select the next visible tab"
        )
        expect(
            HomeNavigationPolicy.adjacentTabID(in: swipeIDs, selected: "today", step: -1) == "popular",
            "a right swipe should select the previous visible tab"
        )
        expect(
            HomeNavigationPolicy.adjacentTabID(in: swipeIDs, selected: "popular", step: -1) == "popular",
            "swiping before the first tab should stay at the boundary"
        )
        expect(
            HomeNavigationPolicy.step(horizontal: 42, vertical: 38) == nil,
            "short diagonal drags should not trigger a tab change"
        )
        expect(
            HomeNavigationPolicy.step(horizontal: -92, vertical: 18) == 1,
            "a decisive left drag should request the next tab"
        )
    }

    // swiftlint:disable:next function_body_length
    mutating func runSearchPresentationChecks() {
        expect(
            SearchPresentation.state(
                query: "",
                isSearching: false,
                titleCount: 0,
                nickCount: 0,
                error: nil
            ) == .discovery,
            "an empty search should show channel discovery"
        )
        expect(
            SearchPresentation.state(
                query: "a",
                isSearching: false,
                titleCount: 0,
                nickCount: 0,
                error: nil
            ) == .needsMoreCharacters,
            "a one-character search should explain the minimum query length"
        )
        expect(
            SearchPresentation.state(
                query: "arama",
                isSearching: true,
                titleCount: 0,
                nickCount: 0,
                error: nil
            ) == .loading,
            "an active request should show the full search skeleton"
        )
        expect(
            SearchPresentation.state(
                query: "arama",
                isSearching: false,
                titleCount: 1,
                nickCount: 1,
                error: nil
            ) == .results,
            "autocomplete matches should show results"
        )
        expect(
            SearchPresentation.state(
                query: "arama",
                isSearching: false,
                titleCount: 0,
                nickCount: 0,
                error: nil
            ) == .empty,
            "a completed request without matches should show an empty state"
        )
        expect(
            SearchPresentation.state(
                query: "arama",
                isSearching: false,
                titleCount: 0,
                nickCount: 0,
                error: "bağlantı yok"
            ) == .failure,
            "a failed request should expose a retry state"
        )
        expect(SearchPresentation.resolve(query: " #123 ") == .entry(id: "123"), "entry queries should route by ID")
        expect(
            SearchPresentation.resolve(query: "@sherlockun besinci sezonu")
                == .profile(username: "sherlockun besinci sezonu"),
            "author queries should preserve the displayed nickname"
        )
        expect(
            SearchPresentation.resolve(query: "swift & ios")
                == .topic(link: "?q=swift%20%26%20ios", title: "swift & ios"),
            "topic searches should use the server's canonical query resolver"
        )
        expect(SearchPresentation.resolve(query: "#abc") == nil, "malformed entry queries should not route as topics")
    }

    mutating func runInternalLinkChecks() {
        expect(
            InternalLinkPolicy.topicLookupLink(for: "valla mı lan") == "?q=valla%20m%C4%B1%20lan",
            "topic lookup links should safely encode Turkish and whitespace"
        )
        expect(
            InternalLinkPolicy.destination(
                for: "applewebdata://5E9E913A-50CE-4B18-8504-A9F1669BE324/?q=valla%20mi%20lan"
            ) == .topicLookup(query: "valla mi lan"),
            "applewebdata bkz links should resolve through the canonical topic lookup"
        )
        expect(
            InternalLinkPolicy.destination(for: "/?q=swift+ios") == .topicLookup(query: "swift ios"),
            "plus-separated bkz queries should decode as spaces"
        )
        expect(
            InternalLinkPolicy.destination(for: "/entry/12345") == .entry(id: "12345"),
            "entry paths should resolve by numeric ID"
        )
        expect(
            InternalLinkPolicy.destination(for: "https://eksisozluk.com/biri/sherlockun%20besinci%20sezonu")
                == .profile(username: "sherlockun besinci sezonu"),
            "same-site absolute profile links should remain native"
        )
        expect(
            InternalLinkPolicy.destination(for: "https://example.com/entry/123") == nil,
            "external hosts should never be interpreted as native links"
        )
        expect(
            InternalLinkPolicy.destination(for: "//example.com/entry/123") == nil,
            "external network-path references should never be interpreted as native links"
        )
        expect(
            InternalLinkPolicy.destination(for: "/entry/not-a-number") == nil,
            "malformed entry links should be ignored instead of reaching navigation"
        )
    }

    mutating func runSozlukImageLinkChecks() {
        expect(
            ImageURLNormalizer.isImageURL("https://soz.lk/i/abc123"),
            "the site's own picture links should count as images"
        )
        expect(!ImageURLNormalizer.isImageURL("https://soz.lk/abc123"), "other short links should stay links")
    }

    mutating func runImageURLChecks() {
        expect(
            ImageRequestPolicy.referer(
                for: URL(string: "https://seyler.ekstat.com/img/story.jpg")!
            ) == "https://eksiseyler.com/",
            "Ekşi Şeyler images should use the matching editorial referer"
        )
        expect(
            ImageURLNormalizer.normalize("//cdn.example.com/photo.jpg")?.absoluteString == "https://cdn.example.com/photo.jpg",
            "protocol-relative image URLs should use HTTPS"
        )
        expect(
            ImageURLNormalizer.normalize("https://cdn.example.com/a.jpg?x=1&amp;y=2")?.absoluteString == "https://cdn.example.com/a.jpg?x=1&y=2",
            "HTML entities should be decoded in image URLs"
        )
        expect(ImageURLNormalizer.isImageURL("https://cdn.example.com/a.webp?size=large"), "query strings should not hide image extensions")
        expect(ImageURLNormalizer.normalize("javascript:alert(1)") == nil, "non-network image URLs should be rejected")

        let gallery = ImageGalleryPresentation(
            imageURLs: [
                "//cdn.example.com/first.png",
                "https://cdn.example.com/second.jpg",
                "//cdn.example.com/first.png",
            ],
            initialIndex: 99
        )
        expect(
            gallery?.imageURLs == [
                "https://cdn.example.com/first.png",
                "https://cdn.example.com/second.jpg",
            ],
            "a gallery presentation should carry normalized images as one value"
        )
        expect(gallery?.initialIndex == 1, "a gallery presentation should clamp its initial selection")
        expect(
            ImageGalleryPresentation(imageURLs: ["", "javascript:alert(1)"], initialIndex: 0) == nil,
            "an empty normalized image set should not present a gallery"
        )

        let html = """
        <a href="https://cdn.example.com/first.png">first</a>
        <img src="//cdn.example.com/second.jpg">
        <a href="https://cdn.example.com/first.png">duplicate</a>
        """
        expect(
            UserProfileParser.extractImageURLs(from: html) == [
                "https://cdn.example.com/first.png",
                "https://cdn.example.com/second.jpg",
            ],
            "extracted images should preserve source order while deduplicating"
        )
    }

    mutating func runExternalLinkChecks() {
        let marked = ExternalLinkPolicy.addingTextMarkers(
            to: #"<a href="https://x.com/example/status/1">kaynak</a>"#
        )
        expect(
            marked.contains("kaynak \u{2197}\u{FE0E}"),
            "external links should use the text-presentation north-east arrow"
        )
        expect(
            !marked.contains("\u{FE0F}"),
            "external link markers should never request emoji presentation"
        )

        let nativeHosts = [
            "https://x.com/example/status/1",
            "https://www.instagram.com/p/example/",
            "https://youtu.be/example",
            "https://m.youtube.com/watch?v=example",
            "https://www.tiktok.com/@example/video/1",
            "https://www.linkedin.com/posts/example",
        ]
        expect(
            nativeHosts.allSatisfy { ExternalLinkPolicy.prefersNativeApp(URL(string: $0)!) },
            "social and media links should prefer their installed native applications"
        )
        expect(
            !ExternalLinkPolicy.prefersNativeApp(URL(string: "https://example.com/x.com")!),
            "unrelated websites should stay in the in-app browser"
        )
        expect(
            !ExternalLinkPolicy.prefersNativeApp(URL(string: "https://notx.com/example")!),
            "lookalike domains should not be treated as native social links"
        )
    }

    // swiftlint:disable:next function_body_length
    mutating func runEntryListChromeChecks() {
        expect(
            EntryListChromePolicy.paginationTouchTargetSize >= 44,
            "pagination controls should meet the minimum touch target"
        )
        expect(
            EntryListChromePolicy.paginationVisualButtonSize <= 34,
            "pagination controls should stay visually compact"
        )
        expect(
            EntryListChromePolicy.paginationVisualButtonSize
                < EntryListChromePolicy.paginationTouchTargetSize,
            "pagination visuals should not fill the entire touch target"
        )
        expect(
            EntryListChromePolicy.paginationControlSpacing >= 12,
            "pagination controls should have unambiguous spacing"
        )
        expect(
            EntryListChromePolicy.leadingPaginationControls == [.first, .previous],
            "first and previous page controls should form the leading group"
        )
        expect(
            EntryListChromePolicy.trailingPaginationControls == [.next, .last],
            "next and last page controls should form the trailing group"
        )

        let middle = Pagination(currentPage: 2, totalPages: 3)
        expect(PaginationControl.first.targetPage(in: middle) == 1, "first should target page one")
        expect(PaginationControl.previous.targetPage(in: middle) == 1, "previous should target the prior page")
        expect(PaginationControl.next.targetPage(in: middle) == 3, "next should target the following page")
        expect(PaginationControl.last.targetPage(in: middle) == 3, "last should target the final page")
        expect(
            !PaginationControl.previous.isEnabled(in: Pagination(currentPage: 1, totalPages: 3)),
            "backward controls should be disabled on the first page"
        )
        expect(
            !PaginationControl.next.isEnabled(in: Pagination(currentPage: 3, totalPages: 3)),
            "forward controls should be disabled on the final page"
        )
        expect(
            EntryListChromePolicy.shouldPresentFilterSwipeOnboarding(hasSeen: false),
            "filter swipe onboarding should appear on first use"
        )
        expect(
            !EntryListChromePolicy.shouldPresentFilterSwipeOnboarding(hasSeen: true),
            "filter swipe onboarding should stay dismissed after completion"
        )
        expect(
            PaginationSelectionPolicy.page(from: " 7 ", totalPages: 20) == 7,
            "manual page input should trim whitespace"
        )
        expect(
            PaginationSelectionPolicy.page(from: "0", totalPages: 20) == 1
                && PaginationSelectionPolicy.page(from: "999", totalPages: 20) == 20,
            "manual page input should stay inside the available range"
        )
        expect(
            PaginationSelectionPolicy.page(from: "2.5", totalPages: 20) == nil,
            "manual page input should reject non-integer values"
        )
        expect(
            PaginationSelectionPolicy.quickPages(currentPage: 10, totalPages: 20)
                == [1, 8, 9, 10, 11, 12, 20],
            "quick page choices should combine boundaries with nearby pages"
        )
        expect(
            PaginationSelectionPolicy.clampedPage(999, totalPages: 20) == 20,
            "wheel selection should clamp to the final available page"
        )
        expect(
            PaginationSelectionPolicy.anchorPages(currentPage: 10, totalPages: 20) == [1, 10, 20],
            "wheel shortcuts should expose first, current, and last without duplicates"
        )
    }

    mutating func runReadingExperienceChecks() {
        let swipes = EntrySwipeConfiguration.standard
        expect(
            swipes.actions(for: .leading, isLoggedIn: false, isOwnEntry: false).isEmpty,
            "signed-out swipes should not offer account actions"
        )
        expect(
            !swipes.allowsFullSwipe(for: .leading, isLoggedIn: false, isOwnEntry: false),
            "an unavailable primary swipe should not promote another action"
        )
        expect(
            EntrySwipeConfiguration.collapsing.allowsFullSwipe(for: .leading, isLoggedIn: false, isOwnEntry: false),
            "folding an entry should need no account"
        )
        expect(
            ReadingContext(request: TopicRequest(link: "/baslik--12?a=popular&p=3"))
                == ReadingContext(request: TopicRequest(link: "/baslik--12?a=popular")),
            "a reading context should ignore the open page"
        )
        expect(
            ReadingContext(request: TopicRequest(link: "/entry/12")) == nil,
            "a single entry should not count as a topic listing"
        )
    }

    mutating func runSettingsPresentationChecks() {
        let signedOut = SettingsPresentationPolicy.sections(isLoggedIn: false)
        expect(
            signedOut.map(\.kind) == [.appearance, .home, .content, .account, .about, .advanced],
            "settings sections should keep a predictable scanning order"
        )

        let signedOutItems = signedOut.flatMap(\.items)
        expect(
            signedOutItems.count == Set(signedOutItems).count,
            "settings items should appear in exactly one section"
        )
        expect(
            signedOut.first(where: { $0.kind == .account })?.items == [.login],
            "signed-out settings should offer login without account-only actions"
        )
        expect(
            signedOut.first(where: { $0.kind == .about })?.items == [.feedback, .privacyPolicy, .support],
            "privacy and support should always be reachable"
        )

        let signedIn = SettingsPresentationPolicy.sections(isLoggedIn: true)
        expect(
            signedIn.first(where: { $0.kind == .account })?.items
                == [.notifications, .accountPreferences, .trackingAndBlocks, .logout],
            "signed-in settings should group account actions together"
        )
        expect(
            SettingsPresentationPolicy.adjustedFontSize(10, delta: -1) == 10,
            "font controls should not go below the supported minimum"
        )
        expect(
            SettingsPresentationPolicy.adjustedFontSize(24, delta: 1) == 24,
            "font controls should not go above the supported maximum"
        )
        let baseMetrics = SettingsPresentationPolicy.layoutMetrics(fontSize: 15)
        let largeMetrics = SettingsPresentationPolicy.layoutMetrics(fontSize: 24)
        expect(
            largeMetrics.rowMinimumHeight > baseMetrics.rowMinimumHeight
                && largeMetrics.horizontalPadding > baseMetrics.horizontalPadding,
            "Settings geometry should grow together with configured text"
        )
        expect(
            largeMetrics.controlMinimumSize >= 44,
            "adaptive Settings controls should preserve minimum tap targets"
        )
    }

    mutating func runAppIconChecks() {
        expect(
            AppIconPresentationPolicy.choices.map(\.title)
                == [
                    "oldschool", "kağıt", "sözlük", "noir", "terminal", "neon", "aurora", "boğaz",
                    "orman", "limon", "kahve", "altın", "kil", "8-bit", "ornament",
                    "çini", "nazar", "çay", "simit", "turşu", "kedi", "plak", "kaset",
                    "origami", "bauhaus", "uzay", "cam",
                ],
            "app icon choices should expose the oldschool primary icon and every alternate"
        )
        let primary = AppIconPresentationPolicy.choices.first
        expect(
            primary?.iconName == nil && primary?.imageName == "AppIconPreview",
            "the oldschool primary icon should stay first"
        )
        let alternates = AppIconPresentationPolicy.alternates
        expect(alternates.count >= 12, "the picker should offer at least twelve alternate icons")
        let titles = AppIconPresentationPolicy.choices.map(\.title)
        expect(Set(titles).count == titles.count, "app icon titles should be unique")
        let iconNames = alternates.compactMap(\.iconName)
        expect(
            iconNames.count == alternates.count && Set(iconNames).count == iconNames.count,
            "alternate icon names should be present and unique"
        )
        expect(
            alternates.allSatisfy { $0.imageName == "\($0.iconName ?? "")@2x" },
            "alternate icon previews should load the registered @2x artwork"
        )
        expect(
            AppIconPresentationPolicy.choices.allSatisfy {
                AppIconPresentationPolicy.title(for: $0.iconName) == $0.title
            },
            "app icon names should round-trip through the Settings presentation policy"
        )
    }

    mutating func runOfflinePlanningChecks() async {
        expect(OfflineDownloadPlanner.pages(for: .fivePages, totalPages: 3) == [1, 2, 3], "five-page downloads should clamp to the topic")
        expect(OfflineDownloadPlanner.pages(for: .fivePages, totalPages: 12) == Array(1...5), "five-page downloads should plan five pages")
        expect(OfflineDownloadPlanner.pages(for: .tenPages, totalPages: 12) == Array(1...10), "ten-page downloads should plan ten pages")
        expect(OfflineDownloadPlanner.pages(for: .allPages, totalPages: 12) == Array(1...12), "all-page downloads should plan the full topic")

        let first = OfflineEntry(id: "1", contentHTML: "one", authorNick: "a", authorID: "a", authorAvatarURL: nil, date: "d", favoriteCount: 0, imageURLs: [])
        let replacement = OfflineEntry(id: "1", contentHTML: "new", authorNick: "a", authorID: "a", authorAvatarURL: nil, date: "d", favoriteCount: 0, imageURLs: [])
        let second = OfflineEntry(id: "2", contentHTML: "two", authorNick: "b", authorID: "b", authorAvatarURL: nil, date: "d", favoriteCount: 0, imageURLs: [])
        expect(OfflineEntry.orderedUnique([first, replacement, second]).map(\.id) == ["1", "2"], "offline entries should deduplicate without changing order")
        expect(OfflineMediaKey.filename(for: "https://cdn.example.com/a.jpg") == OfflineMediaKey.filename(for: "https://cdn.example.com/a.jpg"), "media filenames should be stable")
        expect(OfflineMediaKey.filename(for: "https://cdn.example.com/a.jpg") != OfflineMediaKey.filename(for: "https://cdn.example.com/b.jpg"), "different media URLs should have different filenames")

        let readState = OfflineReadState()
            .settingRead(true, entryID: "1")
            .settingHidesReadEntries(true)
        expect(readState.isRead("1"), "offline read state should mark an entry as read")
        expect(!readState.isRead("2"), "offline read state should leave other entries unread")
        expect(
            readState.visibleEntries(from: [first, second]).map(\.id) == ["2"],
            "hiding read entries should preserve only unread entries in source order"
        )

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("EksilikHarness-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OfflineTopicStore(rootURL: root)
        let request = TopicRequest(link: "/offline-test--42")
        let topic = OfflineTopic(title: "offline test", request: request, contentMode: .normal, pageLimit: .fivePages, totalPages: 2)
        let page = OfflineTopicPage(topicID: topic.id, pageNumber: 1, title: topic.title, entries: [first, second])

        do {
            try await store.saveTopic(topic)
            try await store.savePage(page)
            let loaded = try await store.loadTopic(id: topic.id)
            let loadedPage = try await store.loadPage(topicID: topic.id, pageNumber: 1)
            expect(loaded.completedPages == [1], "saving a page should persist manifest progress")
            expect(loadedPage.entries.map(\.id) == ["1", "2"], "offline pages should round-trip atomically")

            _ = try await store.setEntryRead(topicID: topic.id, entryID: "1", isRead: true)
            _ = try await store.setHidesReadEntries(topicID: topic.id, hides: true)
            let storedReadState = try await store.loadReadState(topicID: topic.id)
            expect(storedReadState.isRead("1"), "offline read markers should persist separately from pages")
            expect(storedReadState.hidesReadEntries, "the hide-read preference should persist per topic")

            _ = try await store.setEntryRead(topicID: topic.id, entryID: "1", isRead: false)
            let clearedReadState = try await store.loadReadState(topicID: topic.id)
            expect(!clearedReadState.isRead("1"), "an entry should be markable as unread again")

            try await store.deleteTopic(id: topic.id)
            let remainingTopics = try await store.listTopics()
            expect(remainingTopics.isEmpty, "deleting an offline topic should remove it")

            try await store.saveTopic(topic)
            let manifest = root.appendingPathComponent(topic.id).appendingPathComponent("manifest.json")
            try Data("not-json".utf8).write(to: manifest, options: .atomic)
            let recoveredTopics = try await store.listTopics()
            let quarantinedFiles = try FileManager.default.contentsOfDirectory(atPath: manifest.deletingLastPathComponent().path)
            expect(recoveredTopics.isEmpty, "a corrupt manifest should not hide other offline topics")
            expect(quarantinedFiles.contains { $0.hasPrefix("manifest-corrupt-") }, "a corrupt manifest should be quarantined")
        } catch {
            expect(false, "offline storage round-trip failed: \(error)")
        }
    }

    mutating func runOfflineSeylerStorageChecks() async {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("EksilikSeylerHarness-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceURL = URL(string: "https://eksiseyler.com/cevrimdisi-yazi")!
        let heroURL = URL(string: "https://seyler.ekstat.com/hero.jpg")!
        let article = SeylerArticle(
            sourceURL: sourceURL,
            title: "çevrimdışı yazı",
            summary: "özet",
            category: "bilim",
            date: "14.08.2026",
            readCount: "42",
            shareCount: nil,
            heroImageURL: heroURL,
            authors: ["yazar"],
            blocks: [.paragraph("ilk paragraf")]
        )
        let store = OfflineSeylerStore(rootURL: root)

        do {
            let saved = try await store.saveArticle(article)
            let loaded = try await store.loadArticle(sourceURL: sourceURL)
            expect(loaded.article == article, "offline Şeyler articles should round-trip atomically")

            let localMedia = try await store.saveMedia(
                Data("image".utf8),
                articleID: saved.id,
                sourceURL: heroURL
            )
            let resolvedMedia = await store.localMediaURL(articleID: saved.id, sourceURL: heroURL)
            expect(resolvedMedia == localMedia, "offline Şeyler media should resolve to its local file")

            try await store.deleteArticle(id: saved.id)
            let remainingArticles = try await store.listArticles()
            let deletedMedia = await store.localMediaURL(articleID: saved.id, sourceURL: heroURL)
            expect(remainingArticles.isEmpty, "deleting an offline Şeyler article should remove it")
            expect(
                deletedMedia == nil,
                "deleting an offline Şeyler article should remove its downloaded media"
            )
        } catch {
            expect(false, "offline Şeyler storage round-trip failed: \(error)")
        }
    }

    mutating func runProfilePaginationChecks() {
        func entry(_ id: String, content: String) -> UserProfile.ProfileEntry {
            UserProfile.ProfileEntry(
                id: id,
                topicTitle: "başlık",
                topicLink: "baslik--1",
                contentHTML: content,
                author: "yazar",
                authorId: "1",
                date: "",
                favoriteCount: 0,
                isFavorited: false,
                voteState: .none,
                isPinned: false,
                imageURLs: []
            )
        }

        let merged = UserProfile.ProfileEntry.orderedUnique([
            entry("1", content: "ilk"),
            entry("2", content: "ikinci"),
            entry("1", content: "tekrar"),
        ])
        expect(merged.map(\.id) == ["1", "2"], "profile pagination should not append duplicate entries")
        expect(merged.first?.contentHTML == "ilk", "profile pagination should keep the first entry value")
    }

    mutating func runProfileConnectionChecks() {
        let profileHTML = """
        <h1 id="user-profile-title" data-nick="sherlockun besinci sezonu"></h1>
        <ul id="user-entry-stats">
          <li><a href="/takipci/sherlockun-besinci-sezonu"><span id="user-follower-count">35</span> takipçi</a></li>
          <li><a href="/takip/sherlockun-besinci-sezonu"><span id="user-following-count">8</span> takip</a></li>
        </ul>
        """
        let profile = UserProfileParser.parse(html: profileHTML)
        expect(
            profile.followerLink == "/takipci/sherlockun-besinci-sezonu",
            "profile parsing should retain the server follower link"
        )
        expect(
            profile.followingLink == "/takip/sherlockun-besinci-sezonu",
            "profile parsing should retain the server following link"
        )

        let connectionsJSON = """
        [
          {"Id": 1, "Picture": "//img.ekstat.com/profiles/altere.jpg", "Nick": {"Value": "altere ses"},
           "IsBuddy": true, "IsFollowCurrentUser": true},
          {"Id": 2, "Picture": "//ekstat.com/img/default-profile-picture-dark.svg", "Nick": {"Value": "ottoviii"}},
          {"Id": 1, "Nick": {"Value": "altere ses"}}
        ]
        """
        let people = (try? ProfileConnectionParser.parse(json: Data(connectionsJSON.utf8))) ?? []
        expect(people.map(\.username) == ["altere ses", "ottoviii"], "follow lists should preserve order and remove duplicates")
        expect(
            people.first?.avatarURL == "https://img.ekstat.com/profiles/altere.jpg",
            "follow list avatars should normalize protocol-relative URLs"
        )
        expect(people.first?.followsYou == true, "reverse-follow state should be retained")
        expect(people.first?.isFollowing == true, "current following state should be retained")
        expect(people.last?.avatarURL == nil, "site default SVG avatars should use the native placeholder")
    }

    mutating func runProfileConnectionRequestChecks() {
        expect(
            EksiEndpoint.profileConnections(path: "/takipci/sherlockun-besinci-sezonu").path
                == "/follower?nick=sherlockun-besinci-sezonu&pageIndex=1",
            "profile connection requests should ask for the list behind the profile link"
        )
        expect(
            !EksiEndpoint.profileConnections(path: "/takipci/sherlockun-besinci-sezonu").omitsAjaxHeader,
            "profile connection lists should be asked for as the site does, over AJAX"
        )
        expect(
            ProfileIdentityPolicy.matchesAuthenticatedUser(
                authenticatedUsername: "Sherlockun Beşinci Sezonu",
                profileUsername: " sherlockun beşinci sezonu "
            ),
            "profile avatar identity should be matched case-insensitively"
        )
    }

    // swiftlint:disable:next function_body_length
    mutating func runMessageParsingChecks() {
        expect(
            EksiEndpoint.messages(page: nil).omitsAjaxHeader,
            "message inbox should use a document GET because the live server rejects AJAX"
        )
        expect(
            EksiEndpoint.messageThread(id: "2541826").omitsAjaxHeader,
            "message conversations should use a document GET because the live server rejects AJAX"
        )
        expect(
            !EksiEndpoint.sendMessage.omitsAjaxHeader && EksiEndpoint.sendMessage.method == .post,
            "message sending should keep its POST contract"
        )
        expect(
            EksiEndpoint.replyMessage.omitsAjaxHeader
                && EksiEndpoint.submitMessageForm(path: "/mesaj/gonder").omitsAjaxHeader,
            "message form posts should be document requests because the live server fails them as AJAX"
        )
        expect(
            MessageSendPolicy.submissions(payload: ["To": "a", "Message": "b"], form: nil, isReply: false)
                .map(\.endpoint.path) == ["/mesaj/sendajax", "/mesaj/yolla"],
            "a new message should keep a second route for when the server fails on the first"
        )
        expect(
            MessageSendPolicy.allowsAnotherRoute(afterStatus: 500)
                && !MessageSendPolicy.allowsAnotherRoute(afterStatus: 403),
            "only server failures and missing routes should lead to another route"
        )
        expect(
            FormURLEncoder.encode(["Message": "a&b = c+d", "To": "altere ses"])
                == "Message=a%26b%20%3D%20c%2Bd&To=altere%20ses",
            "message form fields should safely encode reserved characters"
        )
        let threadHTML = """
        <ul id="threads">
          <li class="unread">
            <article>
              <a href="/mesaj/42">
                <h2>altere ses <small>3</small></h2>
                <p>son mesaj</p>
              </a>
              <footer><time>şimdi</time></footer>
            </article>
          </li>
        </ul>
        """
        let thread = MessageParser.parseThreadList(html: threadHTML).first
        expect(thread?.id == "42", "message thread links should normalize to one server identifier")
        expect(thread?.username == "altere ses", "message parsing should remove the count from the username")
        expect(thread?.messageCount == "3", "message parsing should retain the conversation count")
        expect(thread?.isUnread == true, "message parsing should retain unread state")
        expect(
            MessageParser.threadIdentifier(from: "https://example.com/mesaj/42") == nil,
            "external message-looking links should be rejected"
        )
        expect(
            MessageParser.threadIdentifier(from: "//example.com/mesaj/42") == nil,
            "external network-path message links should be rejected"
        )

        let conversationHTML = """
        <ul id="message-thread">
          <li>
            <article data-message-id="501">
              <h3><a>altere ses</a></h3>
              <p>ilk <strong>mesaj</strong></p>
              <time>10:15</time>
            </article>
          </li>
        </ul>
        """
        let message = MessageContentParser.parse(html: conversationHTML).first
        expect(message?.id == "501", "conversation messages should retain stable server IDs")
        expect(
            message?.contentHTML.contains("<strong>mesaj</strong>") == true,
            "message content should retain inline HTML"
        )
        expect(
            message?.contentText == "ilk mesaj",
            "message content should be converted to plain text before SwiftUI renders it"
        )

        let encodedConversationHTML = """
        <div id="message-thread"><article><p>ilk &amp; ikinci<br>yeni satır &lt;3</p></article></div>
        """
        expect(
            MessageContentParser.parse(html: encodedConversationHTML).first?.contentText
                == "ilk & ikinci\nyeni satır <3",
            "message plain text should decode entities and preserve explicit line breaks"
        )
        expect(
            MessageComposePolicy.payload(recipient: " altere ses ", subject: " #501 ", body: " merhaba ")
                == ["To": "altere ses", "Message": "(#501) merhaba"],
            "message sending should normalize the server form payload"
        )
        expect(
            MessageComposePolicy.payload(
                recipient: "ayatasagun",
                subject: "",
                body: "yanıt",
                threadID: "2541826"
            ) == ["To": "ayatasagun", "Message": "yanıt", "ThreadId": "2541826", "IsReply": "True"],
            "message replies should preserve the live ThreadId and IsReply server fields"
        )
        expect(
            !MessageComposePolicy.canSend(recipient: "altere ses", body: "merhaba", isSending: true),
            "message sending should prevent duplicate submissions"
        )
        expect(
            MessageBubblePresentation.side(
                direction: .outgoing,
                sender: "sherlockun besinci sezonu",
                currentUsername: "sherlockun besinci sezonu"
            ) == .trailing,
            "outgoing messages should align to the trailing edge"
        )
        expect(
            MessageBubblePresentation.side(
                direction: .unknown,
                sender: "altere ses",
                currentUsername: "sherlockun besinci sezonu"
            ) == .leading,
            "legacy incoming messages should align to the leading edge"
        )

        let currentConversationHTML = """
        <div id="message-thread">
          <article class="incoming">
            <p>gelen</p><time>10:15</time>
            <a class="message-report-link" data-id="1995151134">bildir</a>
          </article>
          <article class="outgoing"><p>yanıt</p><time>10:16</time></article>
        </div>
        """
        let currentMessages = MessageContentParser.parse(
            html: currentConversationHTML,
            currentUsername: "sherlockun besinci sezonu",
            participant: "ayatasagun"
        )
        expect(
            currentMessages.map(\.direction) == [.incoming, .outgoing],
            "live message classes should retain direction"
        )
        expect(
            currentMessages.map(\.sender) == ["ayatasagun", "sherlockun besinci sezonu"],
            "live message direction should derive the visible sender"
        )
    }

    mutating func runWidgetAndNotificationChecks() {
        let messageFormHTML = """
        <input name="__RequestVerificationToken" value="page-token" />
        <form id="message-send-form-123">
            <input name="__RequestVerificationToken" value="message-token" />
        </form>
        """
        expect(
            AuthParser.parseCSRFToken(html: messageFormHTML) == "message-token",
            "message forms should prefer their own CSRF token"
        )
        expect(
            WidgetPresentationPolicy.topicLimit(for: .small) == 1,
            "small widgets should show one topic so long titles can wrap"
        )
        expect(
            WidgetPresentationPolicy.titleLineLimit(for: .small) >= 4,
            "small widget titles should have enough lines for readable wrapping"
        )
        expect(
            WidgetPresentationPolicy.topicLimit(for: .medium) == 4
                && WidgetPresentationPolicy.topicLimit(for: .large) == 10,
            "medium and large widgets should retain their existing feed density"
        )
        expect(
            EksiEndpoint.sendMessage.path == "/mesaj/sendajax",
            "new messages should use the server's dedicated send endpoint"
        )
        expect(
            EksiEndpoint.replyMessage.path == "/mesaj/yolla",
            "replies should use the conversation endpoint"
        )
        expect(
            MessageNotificationPolicy.badgeValue(for: .profile, hasUnreadMessages: true) == 1,
            "unread messages should produce a profile-tab badge"
        )
        expect(
            MessageNotificationPolicy.badgeValue(for: .home, hasUnreadMessages: true) == nil,
            "message badges should not appear on unrelated tabs"
        )
    }

    mutating func runUnreadLightChecks() {
        expect(
            MessageNotificationPolicy.badgeValue(
                for: .events, hasUnreadMessages: false, hasUnreadEvents: true
            ) == 1,
            "news from followed people should produce an events-tab badge"
        )
        let lights = try? JSONDecoder().decode(
            UnreadStatus.self,
            from: Data(#"{"HasMessages":false,"HasEvents":true,"HasTrash":false}"#.utf8)
        )
        expect(
            lights?.newAlerts(since: UnreadStatus()) == [.events] && lights?.newAlerts(since: lights!) == [],
            "a light should be news once, when it comes on"
        )
    }

    mutating func runSeylerChecks() {
        let html = """
        <a class="hero-item" href="https://eksiseyler.com/ilk-hikaye">
          <img src="/public/images/layout/empty.png" style="background-image:url('https://seyler.ekstat.com/hero.jpg')">
          <span class="hero-headline">İlk Hikaye</span>
        </a>
        <div class="content-box">
          <div class="content-img"><a href="/ikinci-hikaye"><img data-src="//seyler.ekstat.com/second.jpg"></a></div>
          <div class="content-meta"><span class="meta-category">BİLİM</span><span class="meta-stats">1,2b</span></div>
          <div class="content-title"><a href="/ikinci-hikaye">İkinci Hikaye</a></div>
        </div>
        <div class="mashup-box"><div class="mashup-title"><a href="/ikinci-hikaye">Tekrar</a></div></div>
        <div class="content-box">
          <div class="content-title"><a href="https://example.com/disarisi">Dışarı</a></div>
        </div>
        """
        let stories = SeylerParser.parse(html: html)
        expect(
            stories.map(\.title) == ["İlk Hikaye", "İkinci Hikaye"],
            "Ekşi Şeyler cards should preserve order and remove duplicates"
        )
        expect(stories.first?.isFeatured == true, "the hero card should remain featured")
        expect(stories.last?.category == "BİLİM", "editorial card metadata should be retained")
        expect(
            stories.last?.imageURL?.absoluteString == "https://seyler.ekstat.com/second.jpg",
            "lazy image URLs should normalize"
        )
        expect(SeylerCategory.allCases.count == 7, "the native feed should expose all visible editorial categories")
        expect(SeylerCategory.entertainment.path == "/kategori/eglence", "category paths should match the live site")
    }

    mutating func runOfflineSeylerChecks() {
        let offlineSource = URL(string: "https://eksiseyler.com/ornek-yazi")!
        let offlineArticle = SeylerArticle(
            sourceURL: offlineSource,
            title: "çevrimdışı yazı",
            summary: nil,
            category: nil,
            date: nil,
            readCount: nil,
            shareCount: nil,
            heroImageURL: nil,
            authors: [],
            blocks: [.paragraph("metin")]
        )
        expect(
            OfflineSeylerArticle(article: offlineArticle).id
                == OfflineSeylerArticle(article: offlineArticle).id,
            "saved Şeyler articles should have a stable source-based identity"
        )
        expect(
            (try? JSONDecoder().decode(
                SeylerArticle.self,
                from: JSONEncoder().encode(offlineArticle)
            )) == offlineArticle,
            "native Şeyler articles should survive an offline JSON round trip"
        )
    }

    mutating func runSeylerArticleChecks() {
        let articleHTML = """
        <div class="content-detail" id="content-body-area">
          <div class="content-heading">
            <div class="content-meta">
              <div class="meta-category"><a>EKONOMİ</a><span class="meta-date">13 Ağustos 2026</span></div>
              <div class="meta-stats"><b>1,8b</b> OKUNMA <b>13</b> PAYLAŞIM</div>
            </div>
            <h1 class="content-title">Panda Neden Bugün Yok?</h1>
            <div class="content-spot">Panda'nın kısa hikayesi.</div>
            <div class="cover-img"><img data-src="https://seyler.ekstat.com/cover.jpg"></div>
          </div>
          <div class="mashup-components">
            <div class="content-block"><div class="content-body">
              <p>ilk &amp; ikinci paragraf</p>
              <h3>bir ara başlık</h3>
              <figure><img src="https://seyler.ekstat.com/inside.jpg" alt="arşiv görseli"></figure>
              <blockquote>önemli bir alıntı</blockquote>
            </div></div>
            <div class="content-seperator"><a class="content-author">hibravez</a></div>
          </div>
        </div>
        """
        let article = SeylerArticleParser.parse(
            html: articleHTML,
            sourceURL: URL(string: "https://eksiseyler.com/panda")!
        )
        expect(article?.title == "Panda Neden Bugün Yok?", "the native reader should parse its title")
        expect(article?.readCount == "1,8b", "the native reader should retain read metadata")
        expect(article?.authors == ["hibravez"], "the native reader should retain authors")
        expect(
            article?.blocks == [
                .paragraph("ilk & ikinci paragraf"),
                .heading("bir ara başlık"),
                .image(
                    url: URL(string: "https://seyler.ekstat.com/inside.jpg")!,
                    caption: "arşiv görseli"
                ),
                .quote("önemli bir alıntı"),
            ],
            "the native reader should preserve supported article blocks in source order"
        )
    }
}

private extension Harness {
    // swiftlint:disable:next function_body_length
    mutating func runMessageSendChecks() {
        let threadPage = """
        <form id="message-delete-form" action="/mesaj/sil" method="post">
          <input type="hidden" name="__RequestVerificationToken" value="delete-token" />
        </form>
        <form id="message-send-form-42" action="/mesaj/yolla" method="post">
          <input type="hidden" name="__RequestVerificationToken" value=" reply-token " />
          <input type="hidden" name="ThreadId" value="2541826" />
          <input type="text" name="To" value="altere ses" />
        </form>
        """
        let replyForm = MessageFormParser.sendForm(html: threadPage, isReply: true)
        expect(replyForm?.token == "reply-token", "reply sends should use the token rendered in the reply form")
        expect(replyForm?.threadID == "2541826", "reply sends should keep the server conversation id")
        expect(replyForm?.hiddenFields["To"] == nil, "visible message inputs are composed by the app")
        expect(
            MessageFormParser.sendForm(html: threadPage, isReply: false) == nil,
            "delete or reply forms must never be used for a new message"
        )
        let ajaxForm = """
        <form action="/mesaj/sendajax">
          <input type="hidden" name="__RequestVerificationToken" value="n" />
        </form>
        """
        expect(
            MessageFormParser.sendForm(html: ajaxForm, isReply: false)?.token == "n",
            "new message forms should be found by their ajax action"
        )

        expect(
            MessageSendPolicy.formPages(recipient: "altere ses", threadID: "42").map(\.path) == ["/mesaj/42"],
            "replies should load their conversation for a fresh token"
        )
        expect(
            MessageSendPolicy.formPages(recipient: "altere ses", threadID: nil).map(\.path)
                == ["/mesaj", "/biri/altere%20ses"],
            "new messages should try the inbox then the recipient profile for a fresh token"
        )
        expect(
            MessageSendPolicy.token(form: replyForm, pageToken: "page", cachedToken: "stale") == "reply-token",
            "a fresh form token should replace a stale cached token"
        )
        expect(
            MessageSendPolicy.token(form: nil, pageToken: nil, cachedToken: " cached ") == "cached",
            "the cached token should remain a fallback when form pages are unreachable"
        )
        expect(
            MessageSendPolicy.requestBody(
                payload: ["To": "a", "Message": "b", "ThreadId": "slug", "IsReply": "True"],
                form: replyForm
            ) == ["To": "altere ses", "Message": "b", "ThreadId": "2541826", "IsReply": "True"],
            "reply bodies should use the server recipient and conversation id and drop the duplicated token field"
        )
        expect(
            MessageSendPolicy.requestBody(
                payload: ["To": "a", "Message": "b", "ThreadId": "altere-ses", "IsReply": "True"],
                form: MessageForm(id: nil, action: "/mesaj/yolla", hiddenFields: ["__RequestVerificationToken": "t"])
            ) == ["To": "a", "Message": "b"],
            "a thread link slug must never be sent as a conversation id"
        )
        expect(
            MessageSendPolicy.requestBody(
                payload: ["To": "a", "Message": "b"],
                form: MessageForm(id: nil, action: nil, hiddenFields: [:], messageFieldName: "Content")
            ) == ["To": "a", "Content": "b"],
            "the composed text should travel under the form's own textarea name"
        )
        expect(
            MessageSendPolicy.submitEndpoint(
                form: MessageForm(id: nil, action: "https://eksisozluk.com/mesaj/gonder", hiddenFields: [:]),
                isReply: true
            ).path == "/mesaj/gonder",
            "sends should go where the rendered form submits"
        )
        expect(
            MessageSendPolicy.submitEndpoint(
                form: MessageForm(id: nil, action: "https://example.com/mesaj/gonder", hiddenFields: [:]),
                isReply: false
            ).path == "/mesaj/sendajax",
            "form actions off this site must be ignored"
        )
        expect(
            MessageSendPolicy.outcome(responseBody: Data()) == .unconfirmed
                && MessageSendPolicy.outcome(responseBody: Data("<div>tamam</div>".utf8)) == .unconfirmed,
            "responses without an explicit result must be confirmed against the conversation"
        )
        expect(
            MessageSendPolicy.outcome(
                responseBody: Data(#"<div class="validation-summary-errors"><ul><li>çok kısa</li></ul></div>"#.utf8)
            ) == .rejected(reason: "çok kısa"),
            "rendered validation errors should be shown"
        )

        func message(_ text: String, _ direction: MessageDirection) -> Message {
            Message(id: text, contentHTML: text, contentText: text, sender: "", date: "", direction: direction)
        }
        let before = [message("tamam", .outgoing), message("selam", .incoming)]
        expect(
            !MessageDeliveryPolicy.isDelivered(sent: "tamam", before: before, after: before),
            "an earlier identical message must not confirm a new send"
        )
        expect(
            MessageDeliveryPolicy.isDelivered(
                sent: "tamam",
                before: before,
                after: before + [message("tamam", .outgoing)]
            ),
            "a new outgoing message with the sent text confirms the send"
        )
        expect(
            !MessageDeliveryPolicy.isDelivered(
                sent: "naber",
                before: before,
                after: before + [message("naber", .incoming)]
            ),
            "incoming messages never confirm a send"
        )
        expect(
            MessageDeliveryPolicy.matches(sent: "selam,\n\nnasılsın?", text: "selam, nasılsın?"),
            "rendering differences in spacing and line breaks should still match"
        )
        let inboxThread = MessageThread(
            id: "x",
            username: "Altere Ses",
            preview: "",
            date: "",
            messageCount: "",
            link: "x",
            isUnread: false
        )
        expect(
            MessageDeliveryPolicy.thread(for: "altere ses", in: [inboxThread])?.link == "x",
            "the recipient's conversation should be found in the inbox"
        )
        expect(
            MessageSendPolicy.retainedToken(current: "old", incoming: nil) == "old",
            "pages without a token must not erase the session token"
        )
        expect(
            MessageSendPolicy.retainedToken(current: "old", incoming: "new") == "new",
            "newer page tokens should replace the session token"
        )
        expect(
            MessageSendPolicy.outcome(responseBody: Data(#"{"Success":false,"Message":"dolu"}"#.utf8))
                == .rejected(reason: "dolu"),
            "explicit server rejections should surface their reason"
        )
        expect(
            MessageSendPolicy.outcome(responseBody: Data(#"{"Success":true}"#.utf8)) == .delivered,
            "successful sends should be reported as delivered"
        )
        expect(
            MessageSendPolicy.outcome(responseBody: Data(#"<a id="top-login-link" href="/giris">giriş</a>"#.utf8))
                == .signedOut,
            "login page responses should be reported as signed out"
        )
    }
}

private var harness = Harness()
harness.runBaselineParserChecks()
harness.runWebBootstrapChecks()
harness.runBrowserFetchTransportChecks()
harness.runTopicRequestChecks()
harness.runMainTabChecks()
harness.runStableLoadingChecks()
harness.runEntryLayoutStyleChecks()
harness.runEntryLayoutMigrationChecks()
harness.runEntryRenderingChecks()
harness.runHomeNavigationChecks()
harness.runSearchPresentationChecks()
harness.runInternalLinkChecks()
harness.runImageURLChecks()
harness.runSozlukImageLinkChecks()
harness.runExternalLinkChecks()
harness.runEntryListChromeChecks()
harness.runSettingsPresentationChecks()
harness.runReadingExperienceChecks()
harness.runAppIconChecks()
await harness.runOfflinePlanningChecks()
await harness.runOfflineSeylerStorageChecks()
harness.runProfilePaginationChecks()
harness.runProfileConnectionChecks()
harness.runProfileConnectionRequestChecks()
harness.runMessageParsingChecks()
harness.runMessageSendChecks()
harness.runWidgetAndNotificationChecks()
harness.runUnreadLightChecks()
harness.runSeylerChecks()
harness.runOfflineSeylerChecks()
harness.runSeylerArticleChecks()

if harness.failures.isEmpty {
    print("PASS: \(harness.checks) core checks")
} else {
    for failure in harness.failures {
        fputs("FAIL: \(failure)\n", stderr)
    }
    exit(1)
}
