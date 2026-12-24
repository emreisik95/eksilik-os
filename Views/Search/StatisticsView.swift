import SwiftUI

struct StatisticsIndexView: View {
    var service = TopicService()

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var sections: [StatisticsSection]?
    @State private var error: String?

    var body: some View {
        Group {
            if let sections {
                List(sections) { section in
                    Section(section.title) {
                        ForEach(section.links) { link in
                            if let route = Route(statistics: link) {
                                RouteLink(route: route) {
                                    Text(link.title)
                                        .foregroundColor(themeManager.current.labelColor)
                                        .frame(minHeight: 36)
                                }
                                .listRowBackground(themeManager.current.backgroundColor)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .refreshable { await load() }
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
        .navigationTitle("istatistikler")
        .navigationBarTitleDisplayMode(.inline)
        .task { if sections == nil { await load() } }
    }

    private func load() async {
        error = nil
        do {
            sections = try await service.fetchStatisticsIndex()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct StatisticsPageView: View {
    let path: String
    let title: String
    var service = TopicService()

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var page: StatisticsPage?
    @State private var error: String?

    var body: some View {
        Group {
            if let page {
                if page.rows.isEmpty {
                    EmptyStateView(message: "burada bir şey yok")
                } else {
                    list(page)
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
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if page == nil { await load() } }
    }

    private func list(_ page: StatisticsPage) -> some View {
        List {
            if let note = page.note {
                Text(note)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .listRowBackground(themeManager.current.backgroundColor)
            }
            ForEach(page.rows) { row in
                Group {
                    if let route = row.target.flatMap(Route.init(statistics:)) {
                        RouteLink(route: route) { rowContent(row) }
                    } else {
                        rowContent(row)
                    }
                }
                .listRowBackground(themeManager.current.backgroundColor)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await load() }
    }

    private func rowContent(_ row: StatisticsPage.Row) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(row.id)")
                .font(.footnote.monospacedDigit().weight(.semibold))
                .foregroundColor(themeManager.current.accentColor)
                .frame(minWidth: 24, alignment: .trailing)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title)
                    .foregroundColor(themeManager.current.labelColor)
                if let detail = row.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let value = row.value {
                Text(value)
                    .font(.footnote.monospacedDigit())
                    .foregroundColor(.secondary)
            }
        }
        .frame(minHeight: 36)
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        error = nil
        do {
            page = try await service.fetchStatistics(path: path)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
