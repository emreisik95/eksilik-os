import SwiftUI

struct ProfileExtraView: View {
    let kind: ProfileExtraKind
    let username: String
    var service = UserService()

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var items: [ProfileExtraItem]?
    @State private var error: String?

    var body: some View {
        Group {
            if let items {
                if items.isEmpty {
                    EmptyStateView(message: "burada bir şey yok")
                } else {
                    list(items)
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
        .task { if items == nil { await load() } }
    }

    private func list(_ items: [ProfileExtraItem]) -> some View {
        List(items) { item in
            NavigationLink(value: route(for: item)) {
                HStack {
                    Text(item.title)
                        .foregroundColor(themeManager.current.labelColor)
                    Spacer(minLength: 8)
                    if let detail = item.detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .frame(minHeight: 36)
            }
            .listRowBackground(themeManager.current.backgroundColor)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await load() }
    }

    private func route(for item: ProfileExtraItem) -> Route {
        switch item.target {
        case .author(let nick): return .profile(username: nick)
        case .topicList(let link): return .topicList(link: link, title: item.title)
        case .topic(let link): return .entryList(link: link, title: item.title)
        }
    }

    private func load() async {
        error = nil
        do {
            items = try await service.fetchProfileExtra(kind, username: username)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
