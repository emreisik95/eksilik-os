import SwiftUI

extension OfflineTopicView {
    @ViewBuilder
    func offlineEntry(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        if preferences.entryLayoutStyle.presentation.container == .card {
            offlineEntryContents(rendered, isRead: isRead)
                .background(themeManager.current.cellPrimaryColor)
                .clipShape(RoundedRectangle(
                    cornerRadius: CGFloat(preferences.entryLayoutStyle.presentation.cornerRadius),
                    style: .continuous
                ))
                .overlay {
                    RoundedRectangle(
                        cornerRadius: CGFloat(preferences.entryLayoutStyle.presentation.cornerRadius),
                        style: .continuous
                    )
                    .stroke(themeManager.current.separatorColor.opacity(0.18), lineWidth: 1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
        } else {
            offlineEntryContents(rendered, isRead: isRead)
        }
    }

    @ViewBuilder
    private func offlineEntryContents(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        Group {
            switch preferences.entryLayoutStyle.family {
            case .classic:
                offlineClassicLayout(rendered, isRead: isRead)
            case .eksiApp, .sukela, .eksiDeck:
                offlineSignatureLayout(rendered, isRead: isRead)
            case .xFeed:
                offlineXLayout(rendered, isRead: isRead)
            case .instagram:
                offlineInstagramLayout(rendered, isRead: isRead)
            case .linkedIn:
                offlineLinkedInLayout(rendered, isRead: isRead)
            case .reddit:
                offlineRedditLayout(rendered, isRead: isRead)
            case .reader:
                offlineReaderLayout(rendered, isRead: isRead)
            case .terminal:
                offlineTerminalLayout(rendered, isRead: isRead)
            case .minimal:
                offlineMinimalLayout(rendered, isRead: isRead)
            }
        }
        .opacity(isRead ? 0.58 : 1)
        .animation(.easeOut(duration: 0.2), value: isRead)
    }

    private func offlineClassicLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            offlineBody(rendered)
            offlineStandardMetadata(rendered, isRead: isRead)
        }
        .padding(16)
        .overlay(alignment: .bottom) {
            offlineSeparator(height: 6)
        }
    }

    /// Shared by the layouts that mirror other Ekşi clients: favorites on the
    /// left, author and date right-aligned.
    private func offlineSignatureLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        let family = preferences.entryLayoutStyle.family
        let dateFirst = family == .sukela
        let date = Text(rendered.entry.date)
            .font(.caption)
            .foregroundColor(themeManager.current.dateColor)
        return VStack(alignment: .leading, spacing: 12) {
            offlineBody(rendered)
            HStack(spacing: 10) {
                Label("\(rendered.entry.favoriteCount)", systemImage: "drop")
                    .font(.subheadline)
                    .foregroundColor(themeManager.current.dateColor)
                offlineLikes(rendered)
                    .font(.subheadline)
                    .foregroundColor(themeManager.current.dateColor)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if dateFirst { date }
                    offlineAuthorName(rendered, isRead: isRead, font: .subheadline.weight(.medium))
                    if !dateFirst { date }
                }
                if family != .eksiDeck {
                    offlineAvatar(rendered, size: dateFirst ? 32 : 36)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            if family != .eksiDeck { offlineSeparator(height: 1) }
        }
    }

    private func offlineXLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            offlineAvatar(rendered, size: 42)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 5) {
                    offlineAuthorName(rendered, isRead: isRead, font: .subheadline.weight(.bold))
                    Image(systemName: "checkmark.seal.fill")
                        .font(.caption2)
                        .foregroundColor(themeManager.current.accentColor)
                    Text("· \(rendered.entry.date)")
                        .font(.caption)
                        .foregroundColor(themeManager.current.dateColor)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "arrow.down.circle")
                        .foregroundColor(themeManager.current.dateColor.opacity(0.7))
                }
                offlineBody(rendered)
                offlineSocialLine(rendered)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            offlineSeparator(height: 2)
        }
    }

    private func offlineInstagramLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                offlineAvatar(rendered, size: 36)
                    .overlay(Circle().stroke(themeManager.current.accentColor, lineWidth: 2))
                offlineAuthorName(rendered, isRead: isRead, font: .subheadline.weight(.bold))
                Spacer()
                Image(systemName: "ellipsis")
                    .foregroundColor(themeManager.current.dateColor)
            }
            offlineBody(rendered)
            offlineSocialLine(rendered)
            Text("\(rendered.entry.date) · #\(rendered.entry.id)")
                .font(.caption2)
                .foregroundColor(themeManager.current.dateColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            offlineSeparator(height: 6)
        }
    }

    private func offlineLinkedInLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 10) {
                    offlineAvatar(rendered, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        offlineAuthorName(rendered, isRead: isRead, font: .subheadline.weight(.bold))
                        Text("sözlük yazarı · \(rendered.entry.date)")
                        Text("#\(rendered.entry.id)")
                    }
                    .font(.caption2)
                    .foregroundColor(themeManager.current.dateColor)
                    Spacer()
                    Image(systemName: "ellipsis")
                        .foregroundColor(themeManager.current.dateColor)
                }
                offlineBody(rendered)
            }
            .padding(16)

            offlineMetadataDivider

            HStack {
                Label("\(rendered.entry.favoriteCount)", systemImage: "star")
                offlineLikes(rendered)
                Spacer()
                Label("indirildi", systemImage: "checkmark.circle.fill")
                Spacer()
                Label(isRead ? "okundu" : "okunmadı", systemImage: isRead ? "eye.fill" : "eye")
            }
            .font(.caption.weight(.semibold))
            .foregroundColor(themeManager.current.dateColor)
            .frame(minHeight: 48)
            .padding(.horizontal, 16)
        }
    }

    private func offlineRedditLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 4) {
                Image(systemName: "arrow.up")
                Text(rendered.entry.likeCount.map(String.init) ?? "oy")
                    .font(.caption.weight(.bold))
                Image(systemName: "arrow.down")
            }
            .foregroundColor(themeManager.current.accentColor)
            .frame(width: 44)

            VStack(alignment: .leading, spacing: 10) {
                Text("r/ekşisözlük · \(rendered.entry.authorNick) · \(rendered.entry.date)")
                    .font(.caption2)
                    .foregroundColor(themeManager.current.dateColor)
                    .lineLimit(1)
                offlineBody(rendered)
                HStack(spacing: 16) {
                    Label("entry", systemImage: "text.bubble")
                    Label("indirildi", systemImage: "arrow.down.circle")
                    if isRead {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(themeManager.current.accentColor)
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(themeManager.current.dateColor)
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            offlineSeparator(height: 4)
        }
    }

    private func offlineReaderLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("ENTRY \(rendered.entry.id)")
                    .font(.caption2.weight(.semibold))
                    .tracking(1.3)
                Spacer()
                Image(systemName: isRead ? "bookmark.fill" : "bookmark")
            }
            .foregroundColor(themeManager.current.dateColor)
            offlineBody(rendered)
            HStack(spacing: 10) {
                Rectangle()
                    .fill(themeManager.current.accentColor)
                    .frame(width: 28, height: 2)
                offlineAuthorName(rendered, isRead: isRead, font: .caption.weight(.semibold))
                Text("· \(rendered.entry.date)")
                    .font(.caption)
                    .foregroundColor(themeManager.current.dateColor)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 24)
        .overlay(alignment: .bottom) {
            offlineSeparator(height: 8)
        }
    }

    private func offlineTerminalLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("> \(rendered.entry.authorNick)@eksi \(rendered.entry.date) #\(rendered.entry.id)")
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundColor(themeManager.current.accentColor)
                .lineLimit(1)
            offlineBody(rendered)
            Text("[★ \(rendered.entry.favoriteCount)]  [↑ \(rendered.entry.likeCount ?? 0)]  "
                + "[downloaded]  \(isRead ? "[read]" : "[unread]")")
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundColor(themeManager.current.dateColor)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(themeManager.current.accentColor)
                .frame(width: 3)
        }
        .overlay(alignment: .bottom) {
            offlineSeparator(height: 1)
        }
    }

    private func offlineMinimalLayout(_ rendered: OfflineRenderedEntry, isRead: Bool) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            offlineBody(rendered)
            HStack(spacing: 6) {
                offlineAuthorName(rendered, isRead: isRead, font: .caption.weight(.semibold))
                Text("· \(rendered.entry.date)")
                    .font(.caption2)
                    .foregroundColor(themeManager.current.dateColor)
                    .lineLimit(1)
                Spacer()
                offlineLikes(rendered)
                    .font(.caption)
                    .foregroundColor(themeManager.current.dateColor)
                Label("\(rendered.entry.favoriteCount)", systemImage: "star")
                    .font(.caption)
                    .foregroundColor(themeManager.current.dateColor)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) {
            offlineSeparator(height: 1)
        }
    }

    private func offlineBody(_ rendered: OfflineRenderedEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            EntryTextView(attributedText: rendered.attributedContent, onImageLink: { link in
                let file = OfflineMediaKey.filename(for: link)
                if let index = rendered.localImageURLs.firstIndex(where: { $0.lastPathComponent == file }) {
                    openGallery(rendered.localImageURLs, at: index)
                }
            })
            offlineImages(rendered)
        }
    }
}
