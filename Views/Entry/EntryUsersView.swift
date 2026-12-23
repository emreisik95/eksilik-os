import SwiftUI

struct EntryUsersView: View {
    let kind: EntryUsers.Kind
    let entryID: String
    var service = EntryService()

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var users: EntryUsers?
    @State private var error: String?

    var body: some View {
        Group {
            if let users {
                if users.nicks.isEmpty && users.note == nil {
                    EmptyStateView(message: "henüz kimse yok")
                } else {
                    list(users)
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
            ForEach(users.nicks, id: \.self) { nick in
                NavigationLink(value: Route.profile(username: nick)) {
                    Text(nick)
                        .foregroundColor(themeManager.current.labelColor)
                        .frame(minHeight: 36)
                }
                .listRowBackground(themeManager.current.backgroundColor)
            }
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

    private func load() async {
        error = nil
        do {
            users = try await service.fetchUsers(kind, entryID: entryID)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
