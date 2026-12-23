import Foundation
import UIKit

@MainActor
final class EntryListViewModel: ObservableObject {
    @Published var title = ""
    @Published var entries: [Entry] = []
    @Published var pagination: Pagination = .empty
    @Published var isLoading = false
    @Published var error: String?
    /// A failed change to one entry, which must not replace the loaded list.
    @Published var actionError: String?
    @Published var showAllLinks: [(text: String, link: String)] = []
    @Published var activeFilter: EntryFilter = .none
    @Published var isTracked = false
    @Published private(set) var isLoadingNextPage = false
    @Published private(set) var nextPageFailed = false
    @Published private(set) var resumePage: Int?
    /// First page of what is on screen. Unlike `pagination.currentPage`, it
    /// stays put while further pages are appended.
    @Published private(set) var firstLoadedPage = 1
    /// Changes with every explicit page jump, so the list starts at the top
    /// even when it returns to the page it began with.
    @Published private(set) var pageJumpCount = 0
    /// Pages appended by continuous scrolling, keyed by their first entry.
    @Published private(set) var appendedPageStarts: [String: Int] = [:]

    private let entryService: EntryService
    var topicLink: String { currentRequest.settingPage(nil).pathAndQuery }
    var offlineRequest: TopicRequest { currentRequest.settingPage(nil) }
    var offlineTotalPages: Int { max(1, pagination.totalPages) }
    var shareURL: URL? { currentRequest.shareURL }
    var canLoadCreator: Bool { !topicId.isEmpty }
    private var currentRequest: TopicRequest
    private let isSingleEntry: Bool
    private var topicId = ""
    private var loadGeneration = UUID()
    private let history: ReadingHistoryStore
    private let experience: ReadingExperienceStore

    init(
        link: String,
        entryService: EntryService = EntryService(),
        history: ReadingHistoryStore = .shared,
        experience: ReadingExperienceStore = .shared
    ) {
        self.entryService = entryService
        self.history = history
        self.experience = experience
        let request = TopicRequest(link: link)
        self.currentRequest = request
        self.isSingleEntry = request.path.hasPrefix("entry/")
        self.activeFilter = request.entryFilter
    }

    func loadTopicCreator() async throws -> TopicCreator {
        try await entryService.fetchTopicCreator(topicID: topicId)
    }

    /// Apply a filter and reload entries
    func applyFilter(_ filter: EntryFilter) async {
        let shouldResetContent = EntryFilterTransitionPolicy.shouldResetContent(
            from: activeFilter,
            to: filter
        )
        activeFilter = filter
        currentRequest = currentRequest.applying(filter: filter)
        if shouldResetContent {
            entries = []
            showAllLinks = []
            pagination = .empty
        }
        await loadEntries()
    }

    func loadEntries() async {
        let generation = UUID()
        loadGeneration = generation
        isLoading = true
        error = nil

        do {
            let page = try await entryService.fetchEntries(request: currentRequest)
            guard loadGeneration == generation else { return }
            title = page.title
            pagination = page.pagination
            topicId = page.topicId
            isTracked = page.isTracked
            if !page.slug.isEmpty {
                currentRequest = currentRequest.replacingTopic(slug: page.slug, id: page.topicId)
            }
            showAllLinks = page.showAllLinks
            entries = preParseEntries(page.entries)
            didReplaceEntries(isExplicitPageChange: false)
            prefetchImages()
        } catch {
            guard loadGeneration == generation else { return }
            self.error = error.localizedDescription
        }

        if loadGeneration == generation {
            isLoading = false
        }
    }

    func goToPage(_ page: Int) async {
        let generation = UUID()
        loadGeneration = generation
        isLoading = true
        error = nil

        do {
            let requestedPage = currentRequest.settingPage(page)
            let result = try await entryService.fetchEntriesAtPage(request: currentRequest, page: page)
            guard loadGeneration == generation else { return }
            currentRequest = requestedPage
            title = result.title
            pagination = result.pagination
            topicId = result.topicId
            isTracked = result.isTracked
            if !result.slug.isEmpty {
                currentRequest = currentRequest.replacingTopic(slug: result.slug, id: result.topicId)
            }
            showAllLinks = result.showAllLinks
            entries = preParseEntries(result.entries)
            didReplaceEntries(isExplicitPageChange: true)
            prefetchImages()
        } catch {
            guard loadGeneration == generation else { return }
            self.error = error.localizedDescription
        }

        if loadGeneration == generation {
            isLoading = false
        }
    }

    /// Pre-parse HTML content to NSAttributedString before displaying
    private func preParseEntries(_ raw: [Entry]) -> [Entry] {
        let theme = ThemeManager().current
        let prefs = UserPreferences()

        return raw.map { entry in
            var e = entry
            e.parsedContent = HTMLContentRenderer.render(
                html: entry.contentHTML,
                fontSize: prefs.selectedFontSize,
                fontName: prefs.selectedFont,
                textColorHex: theme.entryTextColor.hexString,
                linkColorHex: theme.linkColor.hexString,
                spoilerBgHex: theme.spoilerBackgroundHex
            )
            return e
        }
    }

    private func prefetchImages() {
        let urls = entries.flatMap(\.imageURLs) + entries.compactMap { $0.author.avatarURL }
        Task { await ImagePipeline.shared.prefetch(urls) }
    }

    func toggleFavorite(for entry: Entry) async {
        guard let current = entries.first(where: { $0.id == entry.id }) else { return }
        let target = !current.isFavorited
        do {
            if target {
                try await entryService.favorite(entryId: entry.id)
            } else {
                try await entryService.unfavorite(entryId: entry.id)
            }
            guard let index = entries.firstIndex(where: { $0.id == entry.id }),
                  entries[index].isFavorited != target else { return }
            entries[index].isFavorited = target
            entries[index].favoriteCount += target ? 1 : -1
        } catch {
            self.error = error.localizedDescription
        }
    }

    func vote(for entry: Entry, rate: Int) async {
        guard let current = entries.first(where: { $0.id == entry.id }) else { return }
        let requested: Entry.VoteState = rate == 1 ? .upvoted : .downvoted
        let remove = (rate == 1 || rate == -1) && current.voteState == requested
        do {
            if remove {
                try await entryService.removeVote(entryId: entry.id, rate: rate)
            } else {
                try await entryService.vote(entryId: entry.id, rate: rate)
            }
            guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
            let next: Entry.VoteState = remove ? .none : requested
            entries[index].likeCount = max(0, entries[index].likeCount + entries[index].voteState.likeDelta(to: next))
            entries[index].voteState = next
        } catch {
            self.error = error.localizedDescription
        }
    }

    func toggleTracking() async {
        guard !topicId.isEmpty else { return }

        do {
            if isTracked {
                try await entryService.untrackTopic(id: topicId)
            } else {
                try await entryService.trackTopic(id: topicId)
            }
            isTracked.toggle()
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows an entry as it reads now, after an edit elsewhere in the app.
    func refreshEntry(id: String) async {
        guard entries.contains(where: { $0.id == id }) else { return }
        do {
            let fresh = preParseEntries([try await entryService.fetchEntry(id: id)])
            guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
            entries[index] = fresh[0]
        } catch {
            actionError = error.localizedDescription
        }
    }

    func deleteEntry(id: String) async {
        do {
            try await entryService.deleteEntry(id: id)
            entries.removeAll { $0.id == id }
        } catch {
            actionError = error.localizedDescription
        }
    }
}

// MARK: - Continuous scrolling and reading position

extension EntryListViewModel {
    func loadNextPage() async {
        guard pagination.hasNextPage, !isLoading, !isLoadingNextPage else { return }
        let generation = loadGeneration
        let page = pagination.currentPage + 1
        isLoadingNextPage = true
        nextPageFailed = false
        defer { isLoadingNextPage = false }

        do {
            let result = try await entryService.fetchEntriesAtPage(request: currentRequest, page: page)
            guard loadGeneration == generation else { return }
            // New entries can push old ones onto the next page meanwhile.
            let known = Set(entries.map(\.id))
            let added = preParseEntries(result.entries.filter { !known.contains($0.id) })
            if let first = added.first { appendedPageStarts[first.id] = page }
            entries += added
            // Advance even if the server repeats a page, or the footer would
            // request the same one forever.
            pagination = Pagination(
                currentPage: page,
                totalPages: max(page, result.pagination.totalPages)
            )
            // Scrolling as far as the offered page answers the offer.
            if let offered = resumePage, page >= offered { resumePage = nil }
            recordPosition()
            prefetchImages()
        } catch {
            guard loadGeneration == generation else { return }
            nextPageFailed = true
        }
    }

    func resumeReading() async {
        guard let page = resumePage else { return }
        await goToPage(page)
    }

    func dismissResume() {
        resumePage = nil
        recordPosition()
    }

    private func didReplaceEntries(isExplicitPageChange: Bool) {
        firstLoadedPage = pagination.currentPage
        appendedPageStarts = [:]
        nextPageFailed = false
        resumePage = nil
        if isExplicitPageChange { pageJumpCount += 1 }
        guard let context = readingContext else { return }
        if !isExplicitPageChange, experience.offersResume {
            resumePage = history.resumePage(
                in: context,
                currentPage: pagination.currentPage,
                totalPages: pagination.totalPages
            )
        }
        // An unanswered offer must survive leaving the topic, so the saved
        // page is only replaced once the reader moves on.
        if resumePage == nil {
            recordPosition()
        } else {
            history.markRead(topicID: context.topicID)
        }
    }

    private func recordPosition() {
        guard resumePage == nil, let context = readingContext else { return }
        history.recordPosition(page: pagination.currentPage, in: context)
    }

    /// Nil for single-entry links, which say nothing about reading the topic.
    private var readingContext: ReadingContext? {
        isSingleEntry ? nil : ReadingContext(request: currentRequest)
    }
}
