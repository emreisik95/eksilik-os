import SwiftUI

/// Menu items for handing a page's address to someone else.
struct PageShareButtons: View {
    let url: URL?
    let shareTitle: String

    var body: some View {
        if let url {
            ShareLink(item: url) {
                Label(shareTitle, systemImage: "square.and.arrow.up")
            }
            Button {
                UIPasteboard.general.url = url
            } label: {
                Label("linki kopyala", systemImage: "link")
            }
        }
    }
}
