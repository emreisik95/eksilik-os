import SwiftUI

struct AdvancedSearchView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var query = AdvancedSearchQuery()
    @State private var limitsDates = false
    @State private var from = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var until = Date()

    /// The site's first entries date from February 1999.
    private static let earliest = DateComponents(
        calendar: Calendar(identifier: .gregorian), year: 1999, month: 2, day: 15
    ).date ?? .distantPast

    private var submittedQuery: AdvancedSearchQuery {
        var result = query
        result.from = limitsDates ? from : nil
        result.until = limitsDates ? until : nil
        return result
    }

    var body: some View {
        Form {
            Section("ne arıyorsun?") {
                TextField("kelimeler", text: $query.keywords)
                TextField("yazar", text: $query.author)
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .listRowBackground(themeManager.current.cellPrimaryColor)

            Section("tarih") {
                Toggle("tarih aralığı seç", isOn: $limitsDates)
                if limitsDates {
                    DatePicker(
                        "başlangıç", selection: $from, in: Self.earliest...Date(), displayedComponents: .date
                    )
                    DatePicker(
                        "bitiş", selection: $until, in: Self.earliest...Date(), displayedComponents: .date
                    )
                }
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)

            Section("süz ve sırala") {
                Toggle("sadece şükela olanlar", isOn: $query.niceOnly)
                Toggle("sadece favorilediklerim", isOn: $query.favoritedOnly)
                Picker("sıralama", selection: $query.sort) {
                    ForEach(AdvancedSearchQuery.Sort.allCases) { sort in
                        Text(sort.title).tag(sort)
                    }
                }
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)

            Section {
                NavigationLink(value: Route.advancedSearchResults(submittedQuery)) {
                    Label("ara", systemImage: "magnifyingglass")
                        .font(.body.weight(.semibold))
                        .foregroundColor(themeManager.current.accentColor)
                }
                .disabled(!submittedQuery.isSearchable)
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)
        }
        .tint(themeManager.current.accentColor)
        .foregroundColor(themeManager.current.labelColor)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle("detaylı arama")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AdvancedSearchResultsView: View {
    @StateObject private var viewModel: AdvancedSearchResultsViewModel
    @EnvironmentObject private var themeManager: ThemeManager

    init(query: AdvancedSearchQuery) {
        self.init(viewModel: AdvancedSearchResultsViewModel(query: query))
    }

    init(viewModel: @autoclosure @escaping () -> AdvancedSearchResultsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        Group {
            if !viewModel.topics.isEmpty {
                topicList
            } else if let error = viewModel.error {
                ErrorView(message: error) {
                    Task { await viewModel.loadMore() }
                }
            } else if viewModel.isLoading || viewModel.hasMore {
                LoadingView()
            } else {
                EmptyStateView(message: "aramana uyan başlık yok")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(viewModel.query.title)
        .navigationBarTitleDisplayMode(.inline)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .task { if viewModel.topics.isEmpty { await viewModel.loadMore() } }
    }

    private var topicList: some View {
        List {
            ForEach(Array(viewModel.topics.enumerated()), id: \.element.id) { index, topic in
                NavigationLink(value: Route.entryList(link: topic.link, title: topic.title)) {
                    TopicRowView(topic: topic, isEven: index % 2 == 0)
                }
                .contextMenu {
                    PageShareButtons(url: TopicRequest(link: topic.link).shareURL, shareTitle: "başlığı paylaş")
                }
                .modifier(TopicListRowStyle(isEven: index % 2 == 0))
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .onAppear {
                    if topic.id == viewModel.topics.last?.id {
                        Task { await viewModel.loadMore() }
                    }
                }
            }
            if viewModel.error != nil {
                Button("kalanını yeniden dene") {
                    Task { await viewModel.loadMore() }
                }
                .listRowBackground(themeManager.current.backgroundColor)
            } else if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowBackground(themeManager.current.backgroundColor)
            }
        }
        .listStyle(.plain)
    }
}
