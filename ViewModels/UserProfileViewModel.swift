import Foundation
import UIKit

@MainActor
final class UserProfileViewModel: ObservableObject {
    @Published var profile: UserProfile?
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var isLoadingEntries = false
    @Published var hasMoreEntries = true
    @Published var error: String?
    @Published var selectedTab: ProfileTab = .entries
    @Published private(set) var changingRelation: ProfileRelation.Kind?
    @Published var actionError: String?
    private var currentPage = 1
    private var currentFilter = "son-entryleri"
    private var entriesGeneration = UUID()

    enum ProfileTab: String, CaseIterable {
        case entries = "son-entryleri"
        case favorites = "favori-entryleri"
        case images = "gorselleri"

        var title: String {
            switch self {
            case .entries: return L10n.Profile.entries
            case .favorites: return L10n.Profile.favorites
            case .images: return L10n.Profile.images
            }
        }
    }

    let statsOptions: [(String, String)] = [
        ("en çok favorilenenler", "en-cok-favorilenen-entryleri"),
        ("son oylananları", "son-oylananlari"),
        ("bu hafta dikkat çekenleri", "bu-hafta-dikkat-cekenleri"),
        ("el emeği göz nuru", "el-emegi-goz-nuru"),
        ("en beğenilenleri", "en-begenilenleri"),
    ]

    private let userService: UserService
    private let entryService: EntryService
    let username: String

    init(username: String, userService: UserService = UserService(), entryService: EntryService = EntryService()) {
        self.username = username
        self.userService = userService
        self.entryService = entryService
    }

    func loadProfile() async {
        guard profile == nil, !isLoading else { return }
        await fetchProfileAndEntries()
    }

    func refreshProfile() async {
        guard !isLoading else { return }
        await fetchProfileAndEntries()
    }

    private func fetchProfileAndEntries() async {
        isLoading = true
        error = nil
        defer { isLoading = false }

        do {
            let result = try await userService.fetchProfile(username: username)
            profile = result
            prefetchImages()
            // Entries are loaded separately via AJAX tab endpoints
            await loadEntries(filter: currentFilter)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func selectTab(_ tab: ProfileTab) async {
        guard selectedTab != tab || currentFilter != tab.rawValue || profile?.entries.isEmpty == true else {
            return
        }
        selectedTab = tab
        await loadEntries(filter: tab.rawValue)
    }

    func loadStatsFilter(_ filter: String) async {
        await loadEntries(filter: filter)
    }

    private func loadEntries(filter: String) async {
        let generation = UUID()
        entriesGeneration = generation
        currentFilter = filter
        currentPage = 1
        hasMoreEntries = true
        isLoadingEntries = true
        isLoadingMore = false
        error = nil
        do {
            let entries = try await userService.fetchProfileEntries(username: username, filter: filter, page: 1)
            guard entriesGeneration == generation, currentFilter == filter else { return }
            let parsed = UserProfile.ProfileEntry.orderedUnique(preParseEntries(entries))
            profile?.entries = parsed
            hasMoreEntries = !parsed.isEmpty
            prefetchImages()
        } catch {
            guard entriesGeneration == generation else { return }
            self.error = error.localizedDescription
        }
        if entriesGeneration == generation {
            isLoadingEntries = false
        }
    }

    func loadMoreEntries() async {
        guard !isLoadingMore, !isLoadingEntries, hasMoreEntries else { return }
        let generation = entriesGeneration
        let filter = currentFilter
        let nextPage = currentPage + 1
        isLoadingMore = true
        defer {
            if entriesGeneration == generation { isLoadingMore = false }
        }
        do {
            let entries = try await userService.fetchProfileEntries(username: username, filter: filter, page: nextPage)
            guard entriesGeneration == generation, currentFilter == filter else { return }
            let parsed = preParseEntries(entries)
            let existing = profile?.entries ?? []
            let merged = UserProfile.ProfileEntry.orderedUnique(existing + parsed)
            let addedCount = merged.count - existing.count
            if parsed.isEmpty || addedCount == 0 {
                hasMoreEntries = false
            } else {
                currentPage = nextPage
                profile?.entries = merged
                prefetchImages()
            }
        } catch {
            guard entriesGeneration == generation else { return }
            self.error = error.localizedDescription
        }
    }

    func toggleRelation(_ kind: ProfileRelation.Kind) async {
        guard changingRelation == nil,
              let relation = profile?.relations.first(where: { $0.kind == kind }) else { return }
        changingRelation = kind
        defer { changingRelation = nil }
        do {
            try await userService.setRelation(kind, authorID: relation.authorID, isActive: !relation.isActive)
            guard let index = profile?.relations.firstIndex(where: { $0.kind == kind }) else { return }
            profile?.relations[index].isActive = !relation.isActive
        } catch {
            actionError = error.localizedDescription
        }
    }

    func vote(for entry: UserProfile.ProfileEntry, rate: Int) async {
        guard let current = profile?.entries.first(where: { $0.id == entry.id }) else { return }
        let requested: Entry.VoteState = rate == 1 ? .upvoted : .downvoted
        let remove = (rate == 1 || rate == -1) && current.voteState == requested
        do {
            if remove {
                try await entryService.removeVote(entryId: entry.id, rate: rate)
            } else {
                try await entryService.vote(entryId: entry.id, rate: rate)
            }
            guard let index = profile?.entries.firstIndex(where: { $0.id == entry.id }),
                  var updated = profile?.entries[index] else { return }
            let next: Entry.VoteState = remove ? .none : requested
            updated.likeCount = max(0, updated.likeCount + updated.voteState.likeDelta(to: next))
            updated.voteState = next
            profile?.entries[index] = updated
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows an entry as it reads now, after an edit elsewhere in the app.
    func refreshEntry(id: String) async {
        guard profile?.entries.contains(where: { $0.id == id }) == true else { return }
        do {
            let fresh = try await entryService.fetchEntry(id: id)
            guard let index = profile?.entries.firstIndex(where: { $0.id == id }),
                  var updated = profile?.entries[index] else { return }
            updated.contentHTML = fresh.contentHTML
            updated.date = fresh.date
            updated.imageURLs = fresh.imageURLs
            profile?.entries[index] = preParseEntries([updated])[0]
        } catch {
            actionError = error.localizedDescription
        }
    }

    func deleteEntry(id: String) async {
        do {
            try await entryService.deleteEntry(id: id)
            profile?.entries.removeAll { $0.id == id }
        } catch {
            actionError = error.localizedDescription
        }
    }

    func toggleFavorite(for entry: UserProfile.ProfileEntry) async {
        guard let current = profile?.entries.first(where: { $0.id == entry.id }) else { return }
        let target = !current.isFavorited
        do {
            if target {
                try await entryService.favorite(entryId: entry.id)
            } else {
                try await entryService.unfavorite(entryId: entry.id)
            }
            guard let index = profile?.entries.firstIndex(where: { $0.id == entry.id }),
                  profile?.entries[index].isFavorited != target else { return }
            profile?.entries[index].isFavorited = target
            profile?.entries[index].favoriteCount += target ? 1 : -1
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func preParseEntries(_ raw: [UserProfile.ProfileEntry]) -> [UserProfile.ProfileEntry] {
        let theme = ThemeManager().current
        let prefs = UserPreferences()

        return raw.map { entry in
            var rendered = entry
            rendered.parsedContent = HTMLContentRenderer.render(
                html: entry.contentHTML,
                fontSize: prefs.selectedFontSize,
                fontName: prefs.selectedFont,
                textColorHex: theme.entryTextColor.hexString,
                linkColorHex: theme.linkColor.hexString,
                spoilerBgHex: theme.spoilerBackgroundHex
            )
            return rendered
        }
    }

    private func prefetchImages() {
        guard let profile else { return }
        let urls = [profile.avatarURL].compactMap { $0 }
            + profile.badges.map(\.imageURL)
            + profile.entries.flatMap(\.imageURLs)
        Task { await ImagePipeline.shared.prefetch(urls) }
    }
}
