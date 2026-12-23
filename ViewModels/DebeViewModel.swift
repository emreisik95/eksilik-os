import Foundation
import UIKit

@MainActor
final class DebeViewModel: ObservableObject {
    @Published var entries: [DebeEntry] = []
    @Published var isLoading = false
    @Published var error: String?

    private let client: HTTPClient
    private var generation = UUID()
    private var loadingEntryIDs = Set<String>()

    init(client: HTTPClient = .shared) {
        self.client = client
    }

    func loadDebe() async {
        let request = UUID()
        generation = request
        loadingEntryIDs.removeAll()
        isLoading = true
        error = nil
        do {
            let html = try await client.fetchHTML(for: .debe)
            guard generation == request else { return }
            entries = DebeParser.parseList(html: html)
        } catch {
            guard generation == request else { return }
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    func toggle(_ entry: DebeEntry) async {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }

        if entries[index].isExpanded {
            entries[index].isExpanded = false
            return
        }

        // Collapse others
        for position in entries.indices { entries[position].isExpanded = false }
        entries[index].isExpanded = true

        // Load content if not yet loaded
        if entries[index].contentHTML == nil, loadingEntryIDs.insert(entry.id).inserted {
            let request = generation
            error = nil
            defer {
                if generation == request { loadingEntryIDs.remove(entry.id) }
            }
            do {
                let html = try await client.fetchHTML(for: .entry(id: entry.id))
                guard generation == request,
                      let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
                if let parsed = DebeParser.parseSingleEntry(html: html) {
                    entries[index].contentHTML = parsed.content
                    entries[index].authorNick = parsed.author
                    entries[index].date = parsed.date
                    entries[index].imageURLs = UserProfileParser.extractImageURLs(from: parsed.content)

                    // Pre-render HTML
                    let theme = ThemeManager().current
                    let prefs = UserPreferences()
                    entries[index].parsedContent = HTMLContentRenderer.render(
                        html: parsed.content,
                        fontSize: prefs.selectedFontSize,
                        fontName: prefs.selectedFont,
                        textColorHex: theme.entryTextColor.hexString,
                        linkColorHex: theme.linkColor.hexString,
                        spoilerBgHex: theme.spoilerBackgroundHex
                    )
                }
            } catch {
                guard generation == request, entries.contains(where: { $0.id == entry.id && $0.isExpanded }) else {
                    return
                }
                self.error = error.localizedDescription
            }
        }
    }
}
