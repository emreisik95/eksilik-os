import SwiftUI

struct EntryUsersView: View {
    let kind: EntryUsers.Kind
    let entryID: String
    var service = EntryService()

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var users: EntryUsers?
    @State private var error: String?
    @State private var query = ""

    var body: some View {
        Group {
            if let users {
                if users.isEmpty {
                    EmptyStateView(message: "henüz kimse yok")
                } else {
                    list(users.matching(query))
                        .searchable(text: $query, prompt: "yazar ara")
                }
            } else if let error {
                ErrorView(message: error) {
                    Task { await load() }
                }
            } else {
                SearchResultsSkeletonView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if users == nil { await load() } }
    }

    private func list(_ users: EntryUsers) -> some View {
        List {
            section("yazarlar", users.nicks)
            section("çaylaklar", users.rookies)
            if let note = users.note {
                Text(note)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .listRowBackground(themeManager.current.backgroundColor)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await load() }
    }

    @ViewBuilder
    private func section(_ title: String, _ nicks: [String]) -> some View {
        if !nicks.isEmpty {
            Section {
                ForEach(nicks, id: \.self) { nick in
                    NavigationLink(value: Route.profile(username: nick)) {
                        Text(nick)
                            .foregroundColor(themeManager.current.labelColor)
                            .frame(minHeight: 36)
                    }
                    .listRowBackground(themeManager.current.backgroundColor)
                }
            } header: {
                Text("\(title) · \(nicks.count)")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(themeManager.current.accentColor)
            }
        }
    }

    private func load() async {
        error = nil
        do {
            users = try await service.fetchUsers(kind, entryID: entryID)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
