import SwiftUI

struct TopicListView: View {
    @StateObject private var viewModel: TopicListViewModel

    init(listType: TopicListViewModel.ListType, year: Int? = nil) {
        let vm = TopicListViewModel(listType: listType)
        vm.year = year
        _viewModel = StateObject(wrappedValue: vm)
    }

    var body: some View {
        TopicListContentView(viewModel: viewModel)
    }
}

struct TopicListContentView: View {
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var blockedStore: BlockedTopicStore
    @ObservedObject var viewModel: TopicListViewModel
    @ObservedObject private var history = ReadingHistoryStore.shared
    @ObservedObject private var experience = ReadingExperienceStore.shared
    var emptyMessage: String = L10n.Common.noTopics

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.topics.isEmpty {
                TopicListSkeletonView()
            } else if let error = viewModel.error, viewModel.topics.isEmpty {
                ErrorView(message: error) {
                    print("🔄 Retry tapped for \(viewModel.listType)")
                    Task { await viewModel.loadTopics() }
                }
            } else if viewModel.topics.isEmpty {
                EmptyStateView(message: emptyMessage)
            } else {
                topicList
            }
        }
        .background(themeManager.current.backgroundColor)
        .task(id: viewModel.listType.rawValue) {
            viewModel.configure(blockedStore: blockedStore)
            guard viewModel.topics.isEmpty else { return }
            await viewModel.loadTopics()
        }
        .refreshable { await viewModel.loadTopics() }
    }

    private var topicList: some View {
        List {
            ForEach(Array(viewModel.topics.enumerated()), id: \.element.id) { index, topic in
                RouteLink(route: .entryList(link: topic.link, title: topic.title)) {
                    TopicRowView(
                        topic: topic,
                        isEven: index % 2 == 0,
                        isRead: experience.dimsReadTopics && history.isRead(link: topic.link)
                    )
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .modifier(TopicListRowStyle(isEven: index % 2 == 0))
                .swipeActions(edge: .leading) {
                    Button(L10n.Home.block) {
                        viewModel.blockTopic(topic.title)
                    }
                    .tint(themeManager.current.accentColor)
                }
                .contextMenu {
                    PageShareButtons(url: TopicRequest(link: topic.link).shareURL, shareTitle: "başlığı paylaş")
                    Divider()
                    if history.isRead(link: topic.link) {
                        Button {
                            history.markUnread(link: topic.link)
                        } label: {
                            Label("okunmadı olarak işaretle", systemImage: "circle")
                        }
                    }
                    Button {
                        blockedStore.addRule(FilterRule(id: UUID(), pattern: topic.title, type: .exact, isEnabled: true))
                        viewModel.topics.removeAll { $0.title == topic.title }
                    } label: {
                        Label(L10n.Home.block, systemImage: "nosign")
                    }
                    Button {
                        blockedStore.addRule(FilterRule(id: UUID(), pattern: topic.title, type: .contains, isEnabled: true))
                        viewModel.topics.removeAll { $0.title.lowercased().contains(topic.title.lowercased()) }
                    } label: {
                        Label(L10n.Home.blockContaining, systemImage: "text.badge.xmark")
                    }
                }
                .onAppear {
                    if topic.id == viewModel.topics.last?.id {
                        Task { await viewModel.loadMore() }
                    }
                }
            }

            if viewModel.isLoadingMore {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .listRowBackground(themeManager.current.backgroundColor)
            }
        }
        .listStyle(.plain)
    }
}

@MainActor @ViewBuilder
// swiftlint:disable:next cyclomatic_complexity function_body_length
func destinationView(for route: Route, onNavigate: @escaping @MainActor (Route) -> Void) -> some View {
    Group {
        switch route {
        case .topicList(let link, let title):
            ChannelTopicListView(link: link, title: title)
        case .entryList(let link, let title):
            EntryListView(link: link, title: title, onNavigate: onNavigate)
        case .entryById(let id):
            EntryListView(link: "entry/\(id)", title: "", onNavigate: onNavigate)
        case .topicFeed(let source):
            switch source {
            case "gundem":
                TopicListView(listType: .popular)
                    .navigationTitle("gündem")
            case "bugun":
                TopicListView(listType: .today)
                    .navigationTitle("bugün")
            case "takip":
                FollowingFeedView()
                    .navigationTitle("takip")
            case "debe":
                DebeView()
                    .navigationTitle("debe")
            default:
                EmptyView()
            }
        case .profile(let username):
            ProfileView(username: username)
        case .profileConnections(let path, let title):
            ProfileConnectionsView(path: path, title: title)
        case .profileExtra(let kind, let username):
            ProfileExtraView(kind: kind, username: username)
        case .badges(let username):
            ProfileBadgesView(username: username)
        case .advancedSearch:
            AdvancedSearchView()
        case .advancedSearchResults(let query):
            AdvancedSearchResultsView(query: query)
        case .statistics(let path?, let title):
            StatisticsPageView(path: path, title: title)
        case .statistics(nil, _):
            StatisticsIndexView()
        case .messageList:
            MessageListView()
        case .composeEntry(let link):
            EntryComposeView(topicLink: link)
        case .editEntry(let id):
            EntryComposeView(editing: id)
        case .entryUsers(let kind, let entryID):
            EntryUsersView(kind: kind, entryID: entryID)
        case .messageThread(let link, let title):
            MessageThreadView(link: link, title: title)
        case .seylerArticle(let urlString, _):
            if let url = URL(string: urlString) {
                SeylerReaderView(url: url)
            } else {
                ErrorView(message: "içerik adresi geçersiz", showRetry: false)
            }
        case .composeMessage(let recipient, let subject, let threadID):
            MessageComposeView(recipient: recipient, subject: subject, threadID: threadID)
        case .login:
            LoginView()
        case .offlineLibrary:
            OfflineLibraryView()
        case .offlineTopic(let id, let title):
            OfflineTopicView(topicID: id, title: title)
        case .settings:
            SettingsView()
        case .webPage(let urlStr, let title):
            if let url = URL(string: urlStr) {
                EksiWebView(url: url)
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
            }
        default:
            EmptyView()
        }
    }
}
