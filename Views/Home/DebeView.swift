import SwiftUI

struct DebeView: View {
    @StateObject private var viewModel: DebeViewModel
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var preferences: UserPreferences
    @Environment(\.openRoute) private var openRoute
    @State private var galleryPresentation: ImageGalleryPresentation?
    private let opensEntries: Bool

    init(opensEntries: Bool = false, viewModel: DebeViewModel? = nil) {
        self.opensEntries = opensEntries
        _viewModel = StateObject(wrappedValue: viewModel ?? DebeViewModel())
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.entries.isEmpty {
                LoadingView()
            } else if let error = viewModel.error, viewModel.entries.isEmpty {
                ErrorView(message: error) {
                    Task { await viewModel.loadDebe() }
                }
            } else {
                debeList
            }
        }
        .background(themeManager.current.backgroundColor)
        .task { await viewModel.loadDebe() }
        .refreshable { await viewModel.loadDebe() }
        .fullScreenCover(item: $galleryPresentation) { presentation in
            ImageLightboxView(presentation: presentation)
        }
    }

    private var debeList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.entries) { entry in
                    VStack(alignment: .leading, spacing: 0) {
                        if opensEntries {
                            RouteLink(route: .entryById(id: entry.id)) {
                                titleRow(entry, chevron: "chevron.right")
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                Task { await viewModel.toggle(entry) }
                            } label: {
                                titleRow(entry, chevron: entry.isExpanded ? "chevron.up" : "chevron.down")
                            }
                            .buttonStyle(.plain)
                        }

                        // Expanded content
                        if !opensEntries, entry.isExpanded {
                            VStack(alignment: .leading, spacing: 8) {
                                if let content = entry.parsedContent {
                                    EntryTextView(
                                        attributedText: content,
                                        onInternalLink: { link in
                                            Route(internalLink: link).map { openRoute?($0) }
                                        },
                                        onImageLink: { link in
                                            let image = ImageGalleryPresentation.position(of: link, in: entry.imageURLs)
                                            openLightbox(images: image.imageURLs, index: image.index)
                                        }
                                    )
                                    EntryImageStrip(imageURLs: entry.imageURLs) { index in
                                        openLightbox(images: entry.imageURLs, index: index)
                                    }
                                } else {
                                    ProgressView()
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                }

                                if let author = entry.authorNick, !author.isEmpty {
                                    HStack {
                                        Text(author)
                                            .font(.caption.weight(.medium))
                                            .foregroundColor(themeManager.current.accentColor)
                                        Spacer()
                                        if let date = entry.date {
                                            Text(date)
                                                .font(.caption2)
                                                .foregroundColor(.gray)
                                        }
                                    }
                                }

                                // Navigate to full topic
                                RouteLink(route: .entryById(id: entry.id)) {
                                    Text("basliga git →")
                                        .font(.caption)
                                        .foregroundColor(themeManager.current.accentColor)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 10)
                        }

                        Divider().overlay(themeManager.current.separatorColor)
                    }
                }
            }
        }
    }

    private func openLightbox(images: [String], index: Int) {
        galleryPresentation = ImageGalleryPresentation(imageURLs: images, initialIndex: index)
    }

    private func titleRow(_ entry: DebeEntry, chevron: String) -> some View {
        HStack {
            Text(entry.topicTitle)
                .font(preferences.readingFont.font(size: CGFloat(preferences.selectedFontSize)))
                .foregroundColor(themeManager.current.labelColor)
                .multilineTextAlignment(.leading)
            Spacer()
            Image(systemName: chevron)
                .font(.caption)
                .foregroundColor(.gray)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
