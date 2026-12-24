import SwiftUI
import UIKit

struct CachedRemoteImage: View {
    private enum Phase {
        case loading
        case loaded(UIImage)
        case failed
    }

    private struct Request: Equatable {
        let url: URL?
        let attempt: Int
    }

    @State private var phase: Phase = .loading
    @State private var attempt = 0

    private let url: URL?
    private let pipeline: ImagePipeline
    var contentMode: ContentMode
    var showsRetry: Bool
    var background: Color

    init(
        url: String,
        contentMode: ContentMode = .fill,
        showsRetry: Bool = true,
        background: Color = .gray.opacity(0.12),
        pipeline: ImagePipeline = .shared
    ) {
        self.url = ImageURLNormalizer.normalize(url)
        self.pipeline = pipeline
        self.contentMode = contentMode
        self.showsRetry = showsRetry
        self.background = background
    }

    var body: some View {
        ZStack {
            background
            switch phase {
            case let .loaded(image):
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            case .loading:
                ProgressView().tint(.gray)
            case .failed:
                Button { attempt += 1 } label: {
                    Image(systemName: showsRetry ? "arrow.clockwise" : "photo")
                        .foregroundColor(.gray)
                        .padding(10)
                }
                .disabled(!showsRetry)
                .accessibilityLabel("görseli yeniden yükle")
            }
        }
        .clipped()
        .task(id: Request(url: url, attempt: attempt)) { await load() }
    }

    @MainActor
    private func load() async {
        guard !Task.isCancelled else { return }
        guard let url else {
            phase = .failed
            return
        }
        phase = .loading
        do {
            let image = try await pipeline.image(for: url)
            if !Task.isCancelled { phase = .loaded(image) }
        } catch {
            if !Task.isCancelled { phase = .failed }
        }
    }
}
