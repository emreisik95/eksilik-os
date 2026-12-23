import SwiftUI

/// The account's followed, muted and blocked authors.
struct RelationListsView: View {
    @StateObject private var viewModel: RelationListViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var authorToRemove: RelatedAuthor?

    init(service: UserService = UserService()) {
        _viewModel = StateObject(wrappedValue: RelationListViewModel(service: service))
    }

    var body: some View {
        VStack(spacing: 0) {
            kindPicker
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle("takip ve engellenmişler")
        .navigationBarTitleDisplayMode(.inline)
        .task { if viewModel.authors.isEmpty { await viewModel.reload() } }
        .confirmationDialog(
            authorToRemove?.nick ?? "",
            isPresented: Binding(get: { authorToRemove != nil }, set: { if !$0 { authorToRemove = nil } }),
            titleVisibility: .visible,
            presenting: authorToRemove
        ) { author in
            Button(viewModel.kind.removeTitle, role: .destructive) {
                Task { await viewModel.remove(author) }
            }
            Button(L10n.Entry.cancel, role: .cancel) {}
        }
        .alert("işlem yapılamadı", isPresented: Binding(
            get: { viewModel.actionError != nil },
            set: { if !$0 { viewModel.actionError = nil } }
        )) {
            Button("tamam", role: .cancel) {}
        } message: {
            Text(viewModel.actionError ?? "")
        }
    }

    private var kindPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ProfileRelation.Kind.allCases, id: \.self) { kind in
                    let isSelected = viewModel.kind == kind
                    Button {
                        Task { await viewModel.select(kind) }
                    } label: {
                        Text(kind.listTitle)
                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? .white : themeManager.current.labelColor)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(
                                isSelected ? themeManager.current.accentColor : themeManager.current.cellPrimaryColor,
                                in: Capsule()
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.authors.isEmpty {
            if let error = viewModel.loadError {
                ErrorView(message: error) {
                    Task { await viewModel.reload() }
                }
            } else if viewModel.isLoading || viewModel.hasMore {
                SearchResultsSkeletonView()
            } else {
                EmptyStateView(message: "bu listede kimse yok")
            }
        } else {
            authorList
        }
    }

    private var authorList: some View {
        List {
            ForEach(viewModel.authors) { author in
                HStack(spacing: 12) {
                    NavigationLink(value: Route.profile(username: author.nick)) {
                        authorLabel(author)
                    }
                    if viewModel.removing.contains(author.id) {
                        ProgressView()
                    } else {
                        Button {
                            authorToRemove = author
                        } label: {
                            Image(systemName: "xmark.circle")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .foregroundColor(.secondary)
                        .accessibilityLabel("\(author.nick): \(viewModel.kind.removeTitle)")
                    }
                }
                .listRowBackground(themeManager.current.backgroundColor)
                .onAppear {
                    if author.id == viewModel.authors.last?.id {
                        Task { await viewModel.loadMore() }
                    }
                }
            }
            if viewModel.loadError != nil {
                Button("kalanını yeniden dene") {
                    Task { await viewModel.loadMore() }
                }
                .listRowBackground(themeManager.current.backgroundColor)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await viewModel.reload() }
    }

    private func authorLabel(_ author: RelatedAuthor) -> some View {
        HStack(spacing: 12) {
            if let avatarURL = author.avatarURL {
                CachedRemoteImage(url: avatarURL, showsRetry: false)
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundColor(.secondary)
                    .frame(width: 40, height: 40)
            }
            Text(author.nick)
                .foregroundColor(themeManager.current.labelColor)
        }
    }
}

/// Settings has no route stack of its own, so the lists bring theirs along;
/// a profile opened from here can then lead anywhere a profile leads.
struct RelationListsSettingsRow: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @StateObject private var navigation = NavigationCoordinator()
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            SettingsNavigationRow(
                icon: "person.2.slash",
                title: "takip ve engellenmişler",
                subtitle: "takip ettiklerin, sessize aldıkların, engellediklerin",
                detail: nil
            )
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isPresented) {
            RouteNavigationStack(coordinator: navigation) {
                RelationListsView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("kapat") { isPresented = false }
                        }
                    }
            }
            .tint(themeManager.current.accentColor)
            .onDisappear { navigation.popToRoot() }
        }
    }
}
