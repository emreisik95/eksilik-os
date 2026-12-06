import Foundation
import UIKit

@MainActor
final class EntryListViewModel: ObservableObject {
    @Published var title = ""
    @Published var entries: [Entry] = []
    @Published var pagination: Pagination = .empty
    @Published var isLoading = false
    @Published var error: String?
    @Published var showAllLinks: [(text: String, link: String)] = []
    @Published var activeFilter: EntryFilter = .none
    @Published var isTracked = false

    private let entryService: EntryService
    var topicLink: String { currentRequest.settingPage(nil).pathAndQuery }
    var offlineRequest: TopicRequest { currentRequest.settingPage(nil) }
    var offlineTotalPages: Int { max(1, pagination.totalPages) }
    private var currentRequest: TopicRequest
    private var topicId = ""
    private var loadGeneration = UUID()

    init(link: String, entryService: EntryService = EntryService()) {
        self.entryService = entryService
        let request = TopicRequest(link: link)
        self.currentRequest = request
        self.activeFilter = request.entryFilter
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
        let theme = ThemeManager.activePalette()
        let prefs = UserPreferences()

        return raw.map { entry in
            var e = entry
            e.parsedContent = HTMLContentRenderer.render(
                html: entry.contentHTML,
                fontSize: prefs.selectedFontSize,
                readingFont: prefs.readingFont,
                textColorHex: theme.entryText.hexString,
                linkColorHex: theme.link.hexString,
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
            entries[index].voteState = remove ? .none : requested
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

    func deleteEntry(id: String) async {
        do {
            try await entryService.deleteEntry(id: id)
            entries.removeAll { $0.id == id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
