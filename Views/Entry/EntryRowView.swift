// This production renderer intentionally keeps all entry families together
// so previews and live rows cannot drift into separate implementations.
// swiftlint:disable file_length
import SwiftUI
import UIKit

struct EntryRowView: View { // swiftlint:disable:this type_body_length
    let entry: Entry
    let isEven: Bool
    let styleOverride: EntryLayoutStyle?
    private let onNavigate: @MainActor (Route) -> Void
    let onFavorite: () -> Void
    let onUpvote: () -> Void
    let onDownvote: () -> Void
    let onOpenImages: ([String], Int) -> Void
    let onDelete: (() -> Void)?

    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var session: SessionManager
    @EnvironmentObject var preferences: UserPreferences
    @ScaledMetric(relativeTo: .body) private var systemSpacingScale: CGFloat = 1
    @State private var showActions = false
    @State private var pendingRoute: Route?
    @State private var moderationMessage: String?
    @State private var confirmsDelete = false

    init(
        entry: Entry,
        isEven: Bool,
        styleOverride: EntryLayoutStyle? = nil,
        onNavigate: @escaping @MainActor (Route) -> Void,
        onFavorite: @escaping () -> Void,
        onUpvote: @escaping () -> Void,
        onDownvote: @escaping () -> Void,
        onOpenImages: @escaping ([String], Int) -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        self.entry = entry
        self.isEven = isEven
        self.styleOverride = styleOverride
        self.onNavigate = onNavigate
        self.onFavorite = onFavorite
        self.onUpvote = onUpvote
        self.onDownvote = onDownvote
        self.onOpenImages = onOpenImages
        self.onDelete = onDelete
    }

    private var isOwnEntry: Bool {
        session.isLoggedIn && entry.author.nick == session.username
    }

    private var canVote: Bool { session.isLoggedIn && !isOwnEntry }

    /// The site lists who favourited an entry only to signed-in visitors.
    private var opensFavoriters: Bool { session.isLoggedIn && entry.favoriteCount > 0 }

    private var style: EntryLayoutStyle {
        EntryRowRenderingPolicy.style(
            preferred: preferences.entryLayoutStyle,
            override: styleOverride
        )
    }
    private var presentation: EntryLayoutPresentation { style.presentation }
    private var metrics: EntryLayoutMetrics {
        EntryLayoutMetrics(
            fontSize: preferences.selectedFontSize,
            presentation: presentation
        )
    }

    private var adaptiveScale: CGFloat {
        min(1.55, max(0.9, CGFloat(metrics.scale) * systemSpacingScale))
    }

    private var minimumActionTarget: CGFloat {
        max(44, 44 * min(1.25, max(1, adaptiveScale)))
    }

    private func scaled(_ value: CGFloat) -> CGFloat {
        value * adaptiveScale
    }

    private var secondaryTextColor: Color {
        themeManager.current.dateColor.opacity(0.65)
    }

    private var actionButtonColor: Color {
        themeManager.current.dateColor.opacity(0.5)
    }

    var body: some View {
        rowContainer
            .confirmationDialog("", isPresented: $showActions) {
                Group {
                    if entry.canEdit {
                        Button(L10n.Entry.edit) { pendingRoute = .editEntry(id: entry.id) }
                    }
                    if entry.canDelete && onDelete != nil {
                        Button(L10n.Entry.delete, role: .destructive) { confirmsDelete = true }
                    }
                    if isOwnEntry && entry.likeCount > 0 {
                        Button(EntryUsers.Kind.likes.title) {
                            pendingRoute = .entryUsers(.likes, entryID: entry.id)
                        }
                    }
                    if opensFavoriters {
                        Button(EntryUsers.Kind.favorites.title) {
                            pendingRoute = .entryUsers(.favorites, entryID: entry.id)
                        }
                    }
                }

                // Share
                Button(L10n.Entry.shareLink) {
                    shareItems([entry.shareURL])
                }
                Button(L10n.Entry.shareScreenshot) {
                    shareEntryScreenshot()
                }
                Button(L10n.Entry.copyEntry) {
                    UIPasteboard.general.string = entry.contentHTML.strippingHTML
                }
                Button(L10n.Entry.copyNumber) {
                    UIPasteboard.general.string = "#\(entry.id)"
                }
                if let slug = entry.seylerSlug {
                    Button(L10n.Entry.openSeyler) {
                        pendingRoute = .seylerArticle(url: "https://seyler.eksisozluk.com/\(slug)", title: "")
                    }
                }

                // Actions requiring login
                if canVote {
                    Button(L10n.Entry.sendMessage) {
                        pendingRoute = .composeMessage(
                            recipient: entry.author.nick,
                            subject: "#\(entry.id)",
                            threadID: nil
                        )
                    }
                    Button(L10n.Entry.blockAuthor, role: .destructive) {
                        Task { await blockAuthor() }
                    }
                }

                if !isOwnEntry {
                    Button(L10n.Entry.reportEntry, role: .destructive) {
                        pendingRoute = .webPage(
                            url: entryURL,
                            title: L10n.Entry.reportEntry
                        )
                    }
                }

                Button(L10n.Entry.modlog) {
                    if let url = URL(string: "https://eksisozluk.com/entry/\(entry.id)/modlog") {
                        UIApplication.shared.open(url)
                    }
                }

                Button(L10n.Entry.cancel, role: .cancel) {}
            }
            .onChange(of: pendingRoute) { route in
                if let route {
                    onNavigate(route)
                    pendingRoute = nil
                }
            }
            .task(id: entry.id) {
                await ImagePipeline.shared.prefetch(entry.imageURLs + [entry.author.avatarURL].compactMap { $0 })
            }
            .alert("moderasyon", isPresented: moderationAlertBinding) {
                Button("tamam", role: .cancel) { moderationMessage = nil }
            } message: {
                Text(moderationMessage ?? "")
            }
            .alert(L10n.Entry.deleteQuestion, isPresented: $confirmsDelete) {
                Button(L10n.Entry.delete, role: .destructive) { onDelete?() }
                Button(L10n.Entry.cancel, role: .cancel) {}
            }
    }

    @ViewBuilder
    private var rowContainer: some View {
        if presentation.container == .card {
            rowContents
                .background(themeManager.current.cellPrimaryColor)
                .clipShape(RoundedRectangle(
                    cornerRadius: CGFloat(metrics.cornerRadius),
                    style: .continuous
                ))
                .overlay {
                    RoundedRectangle(
                        cornerRadius: CGFloat(metrics.cornerRadius),
                        style: .continuous
                    )
                    .stroke(themeManager.current.separatorColor.opacity(0.18), lineWidth: 1)
                }
                .padding(.horizontal, scaled(12))
                .padding(.vertical, scaled(6))
                .background(themeManager.current.backgroundColor)
        } else {
            rowContents
                .background(rowBackgroundColor)
        }
    }

    @ViewBuilder
    private var rowContents: some View {
        switch style.family {
        case .classic:
            classicLayout
        case .eksiApp:
            eksiAppLayout
        case .sukela:
            sukelaLayout
        case .eksiDeck:
            eksiDeckLayout
        case .xFeed:
            xLayout
        case .instagram:
            instagramLayout
        case .linkedIn:
            linkedInLayout
        case .reddit:
            redditLayout
        case .reader:
            readerLayout
        case .terminal:
            terminalLayout
        case .minimal:
            minimalLayout
        }
    }

    private var classicLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: scaled(14)) {
                entryContent
                standardMetadataRow
            }
            .padding(scaled(16))
            actionDivider
            actionBar
            layoutSeparator(height: 6)
        }
    }

    private var eksiAppLayout: some View {
        VStack(alignment: .trailing, spacing: 0) {
            VStack(alignment: .trailing, spacing: scaled(8)) {
                entryContent
                HStack(spacing: scaled(4)) {
                    dropFavoriteButton
                    compactVoteButtons
                    Spacer()
                    shareButton
                    moreButton
                }
                signature(dateFirst: false, avatar: 36)
            }
            .padding(.horizontal, scaled(16))
            .padding(.vertical, scaled(14))
            layoutSeparator(height: 1)
        }
    }

    private var sukelaLayout: some View {
        VStack(alignment: .trailing, spacing: 0) {
            VStack(alignment: .trailing, spacing: scaled(8)) {
                entryContent
                signature(dateFirst: true, avatar: 32)
                HStack(spacing: scaled(4)) {
                    Spacer()
                    moreButton
                    dropFavoriteButton
                    compactVoteButtons
                    shareButton
                }
            }
            .padding(.horizontal, scaled(14))
            .padding(.top, scaled(12))
            .padding(.bottom, scaled(4))
            layoutSeparator(height: 1)
        }
    }

    private var eksiDeckLayout: some View {
        VStack(alignment: .leading, spacing: scaled(8)) {
            entryContent
            HStack(spacing: scaled(2)) {
                dropFavoriteButton
                compactVoteButtons
                moreButton
                Spacer(minLength: scaled(4))
                signature(dateFirst: false, avatar: nil)
            }
        }
        .padding(.horizontal, scaled(14))
        .padding(.vertical, scaled(12))
    }

    /// The right-aligned author and date the Ekşi clients close an entry with.
    private func signature(dateFirst: Bool, avatar: CGFloat?) -> some View {
        Button(action: openAuthor) {
            HStack(spacing: scaled(10)) {
                VStack(alignment: .trailing, spacing: scaled(2)) {
                    if dateFirst { signatureDate }
                    Text(entry.author.nick)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(themeManager.current.accentColor)
                    if !dateFirst { signatureDate }
                }
                .lineLimit(1)
                if let avatar {
                    entryAvatar(size: scaledAvatar(avatar))
                }
            }
            .frame(minHeight: minimumActionTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.author.nick), \(entry.date)")
        .accessibilityHint("yazar profilini açar")
    }

    private var signatureDate: some View {
        Text(entry.date)
            .font(.caption)
            .foregroundColor(secondaryTextColor)
    }

    private var dropFavoriteButton: some View {
        favoriteControl {
            Image(systemName: entry.isFavorited ? "drop.fill" : "drop")
        } count: {
            Text("\(entry.favoriteCount)")
        }
        .font(.subheadline)
        .foregroundColor(entry.isFavorited ? themeManager.current.accentColor : actionButtonColor)
    }

    /// The icon favourites the entry; the number next to it opens who did.
    private func favoriteControl<Icon: View, Count: View>(
        minHeight: CGFloat? = nil,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder count: () -> Count
    ) -> some View {
        let height = minHeight ?? minimumActionTarget
        return HStack(spacing: 0) {
            Button(action: onFavorite) {
                HStack(spacing: scaled(4)) {
                    icon()
                    if !opensFavoriters { count() }
                }
                .frame(minWidth: minimumActionTarget, minHeight: height)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(entry.isFavorited ? "favoriden çıkar" : "favoriye ekle")
            .accessibilityValue("\(entry.favoriteCount) favori")

            if opensFavoriters {
                Button {
                    onNavigate(.entryUsers(.favorites, entryID: entry.id))
                } label: {
                    count()
                        .lineLimit(1)
                        .frame(minWidth: scaled(30), minHeight: height, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(entry.favoriteCount) favori")
                .accessibilityHint("favorileyenleri açar")
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var compactVoteButtons: some View {
        if canVote {
            Button(action: onUpvote) {
                HStack(spacing: scaled(4)) {
                    Image(systemName: "chevron.up")
                    likeCountText
                }
                .font(.subheadline)
                .foregroundColor(entry.voteState == .upvoted
                    ? themeManager.current.accentColor
                    : actionButtonColor)
                .frame(minWidth: minimumActionTarget, minHeight: minimumActionTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("şükela")
            .accessibilityValue(likeCountDescription)
            .accessibilityAddTraits(entry.voteState == .upvoted ? .isSelected : [])

            Button(action: onDownvote) {
                Image(systemName: "chevron.down")
                    .foregroundColor(entry.voteState == .downvoted ? .red : actionButtonColor)
                    .frame(width: minimumActionTarget, height: minimumActionTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("çok kötü")
            .accessibilityAddTraits(entry.voteState == .downvoted ? .isSelected : [])
        } else {
            likeTally
        }
    }

    private var likeCountDescription: String { "\(entry.likeCount) şükela" }

    /// The site leaves the number out while nobody has liked an entry.
    @ViewBuilder
    private var likeCountText: some View {
        if entry.likeCount > 0 {
            Text("\(entry.likeCount)")
                .lineLimit(1)
        }
    }

    /// The like count where there is no vote button to carry it. Only the
    /// author can see who the likes came from.
    @ViewBuilder
    private func likeTally<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        if entry.likeCount > 0 {
            if isOwnEntry {
                Button {
                    onNavigate(.entryUsers(.likes, entryID: entry.id))
                } label: {
                    label()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(likeCountDescription)
                .accessibilityHint("şükela verenleri açar")
            } else {
                label()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(likeCountDescription)
            }
        }
    }

    private var likeTally: some View {
        likeTally { likeTallyLabel }
    }

    private var likeTallyLabel: some View {
        HStack(spacing: scaled(4)) {
            Image(systemName: "chevron.up")
            likeCountText
        }
        .font(.subheadline)
        .foregroundColor(actionButtonColor)
        .frame(minWidth: minimumActionTarget, minHeight: minimumActionTarget)
        .contentShape(Rectangle())
    }

    private var xLayout: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: scaled(12)) {
                avatarOnlyButton(size: scaledAvatar(42))

                VStack(alignment: .leading, spacing: scaled(10)) {
                    HStack(spacing: scaled(5)) {
                        authorNameButton(font: .subheadline.weight(.bold))
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption2)
                            .foregroundColor(themeManager.current.accentColor)
                        Text("· \(entry.date)")
                            .font(.caption)
                            .foregroundColor(secondaryTextColor)
                            .lineLimit(1)
                        Spacer(minLength: scaled(4))
                        moreButton
                    }

                    entryContent
                    actionBar
                        .padding(.horizontal, -scaled(10))
                }
            }
            .padding(.horizontal, scaled(14))
            .padding(.vertical, scaled(14))
            layoutSeparator(height: 2)
        }
    }

    private var instagramLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: scaled(10)) {
                avatarOnlyButton(size: scaledAvatar(36))
                    .overlay(Circle().stroke(themeManager.current.accentColor, lineWidth: 2))
                authorNameButton(font: .subheadline.weight(.bold))
                Spacer()
                Text("#\(entry.id)")
                    .font(.caption2)
                    .foregroundColor(secondaryTextColor)
                moreButton
            }
            .padding(.horizontal, scaled(14))
            .padding(.top, scaled(14))
            .padding(.bottom, scaled(12))

            VStack(alignment: .leading, spacing: scaled(12)) {
                entryContent
                actionBar
                    .padding(.horizontal, -scaled(10))
                Text(entry.date)
                    .font(.caption2)
                    .foregroundColor(secondaryTextColor)
            }
            .padding(.horizontal, scaled(14))
            .padding(.bottom, scaled(14))
            layoutSeparator(height: 6)
        }
    }

    private var linkedInLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: scaled(14)) {
                HStack(alignment: .top, spacing: scaled(10)) {
                    avatarOnlyButton(size: scaledAvatar(44))
                    VStack(alignment: .leading, spacing: scaled(2)) {
                        authorNameButton(font: .subheadline.weight(.bold))
                        Text("sözlük yazarı · \(entry.date)")
                        Text("#\(entry.id)")
                    }
                    .font(.caption2)
                    .foregroundColor(secondaryTextColor)
                    Spacer()
                    moreButton
                }
                entryContent
            }
            .padding(scaled(16))
            actionDivider
            linkedInActionBar
        }
    }

    private var redditLayout: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: scaled(10)) {
                redditVoteRail
                VStack(alignment: .leading, spacing: scaled(10)) {
                    HStack(spacing: scaled(4)) {
                        Text("r/ekşisözlük")
                            .fontWeight(.semibold)
                            .foregroundColor(themeManager.current.accentColor)
                        Text("· \(entry.author.nick) · \(entry.date)")
                            .foregroundColor(secondaryTextColor)
                            .lineLimit(1)
                        Spacer(minLength: scaled(4))
                    }
                    .font(.caption2)
                    entryContent
                    redditActionBar
                }
            }
            .padding(.horizontal, scaled(12))
            .padding(.vertical, scaled(14))
            layoutSeparator(height: 4)
        }
    }

    private var readerLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: scaled(20)) {
                HStack {
                    Text("ENTRY \(entry.id)")
                        .font(.caption2.weight(.semibold))
                        .tracking(1.3)
                        .foregroundColor(secondaryTextColor)
                    Spacer()
                    Image(systemName: "book.closed")
                        .foregroundColor(secondaryTextColor)
                }
                entryContent
                HStack(spacing: scaled(10)) {
                    Rectangle()
                        .fill(themeManager.current.accentColor)
                        .frame(width: scaled(28), height: max(2, scaled(2)))
                    authorNameButton(font: .caption.weight(.semibold))
                    Text("· \(entry.date)")
                        .font(.caption)
                        .foregroundColor(secondaryTextColor)
                }
            }
            .padding(.horizontal, scaled(22))
            .padding(.vertical, scaled(24))
            actionBar
            layoutSeparator(height: 8)
        }
    }

    private var terminalLayout: some View {
        VStack(alignment: .leading, spacing: scaled(12)) {
            HStack(spacing: scaled(8)) {
                Text(">")
                    .foregroundColor(themeManager.current.accentColor)
                Text("\(entry.author.nick)@eksi")
                    .foregroundColor(themeManager.current.accentColor)
                Text("\(entry.date) #\(entry.id)")
                    .foregroundColor(secondaryTextColor)
                    .lineLimit(1)
                Spacer()
            }
            .font(.system(.caption, design: .monospaced).weight(.semibold))
            entryContent
            terminalActionBar
        }
        .padding(.horizontal, scaled(14))
        .padding(.vertical, scaled(14))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(themeManager.current.accentColor)
                .frame(width: 3)
        }
        .overlay(alignment: .bottom) {
            layoutSeparator(height: 1)
        }
    }

    private var minimalLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: scaled(15)) {
                entryContent
                HStack(spacing: scaled(6)) {
                    authorNameButton(font: .caption.weight(.semibold))
                    Text("· \(entry.date)")
                        .font(.caption2)
                        .foregroundColor(secondaryTextColor)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, scaled(16))
            .padding(.top, scaled(18))
            actionBar
            layoutSeparator(height: 1)
        }
    }

    private func layoutSeparator(height: CGFloat) -> some View {
        Rectangle()
            .fill(themeManager.current.separatorColor.opacity(0.25))
            .frame(height: max(1, scaled(height)))
    }

    private var redditVoteRail: some View {
        VStack(spacing: 0) {
            if canVote {
                Button(action: onUpvote) {
                    Image(systemName: entry.voteState == .upvoted ? "arrow.up.circle.fill" : "arrow.up")
                        .foregroundColor(entry.voteState == .upvoted
                            ? themeManager.current.accentColor
                            : actionButtonColor)
                }
                .buttonStyle(.plain)
                .frame(width: minimumActionTarget, height: minimumActionTarget)
                .accessibilityLabel("şükela")
                .accessibilityValue(likeCountDescription)
                Text(entry.likeCount > 0 ? "\(entry.likeCount)" : "oy")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundColor(entry.voteState == .upvoted
                        ? themeManager.current.accentColor
                        : secondaryTextColor)
                    .frame(width: minimumActionTarget, height: max(scaled(32), 32))
                    .accessibilityHidden(true)
                Button(action: onDownvote) {
                    Image(systemName: entry.voteState == .downvoted ? "arrow.down.circle.fill" : "arrow.down")
                        .foregroundColor(entry.voteState == .downvoted ? .red : actionButtonColor)
                }
                .buttonStyle(.plain)
                .frame(width: minimumActionTarget, height: minimumActionTarget)
                .accessibilityLabel("çok kötü")
            } else {
                likeTally
            }
        }
        .frame(width: minimumActionTarget)
    }

    private var rowBackgroundColor: Color {
        if style.family == .eksiApp || (style.family == .sukela && isEven) {
            return themeManager.current.backgroundColor
        }
        if (style.family == .xFeed || style.family == .minimal) && !isEven {
            return themeManager.current.cellSecondaryColor
        }
        return themeManager.current.cellPrimaryColor
    }

    private var entryContent: some View {
        VStack(
            alignment: .leading,
            spacing: max(scaled(8), CGFloat(metrics.contentSpacing) - scaled(4))
        ) {
            EntryTextView(
                attributedText: entry.parsedContent,
                onInternalLink: { link in
                    Task { await openInternalLink(link) }
                },
                onImageLink: { link in
                    let image = ImageGalleryPresentation.position(of: link, in: entry.imageURLs)
                    onOpenImages(image.imageURLs, image.index)
                }
            )

            EntryImageStrip(
                imageURLs: entry.imageURLs,
                size: imageSize,
                cornerRadius: scaled(8),
                spacing: scaled(8)
            ) { index in
                onOpenImages(entry.imageURLs, index)
            }
        }
    }

    private var imageSize: CGSize {
        let base: CGSize
        switch style.family {
        case .xFeed, .minimal, .terminal: base = CGSize(width: 140, height: 100)
        case .instagram, .reader: base = CGSize(width: 196, height: 146)
        case .linkedIn: base = CGSize(width: 184, height: 132)
        default: base = CGSize(width: 160, height: 120)
        }
        let scale = min(1.35, max(0.95, adaptiveScale))
        return CGSize(width: base.width * scale, height: base.height * scale)
    }

    @ViewBuilder
    private var metadataBeforeContent: some View {
        switch presentation.metadataPlacement {
        case .authorHeader:
            standardMetadataRow
            metadataDivider
        case .metadataHeader:
            dateHeader
            metadataDivider
        case .footer, .inlineFooter:
            EmptyView()
        }
    }

    @ViewBuilder
    private var metadataAfterContent: some View {
        switch presentation.metadataPlacement {
        case .footer:
            standardMetadataRow
        case .inlineFooter:
            inlineMetadataRow
        case .authorHeader:
            dateHeader
        case .metadataHeader:
            authorButton
        }
    }

    private var standardMetadataRow: some View {
        HStack(alignment: .center, spacing: scaled(10)) {
            authorButton
            Spacer(minLength: scaled(12))
            dateBlock
        }
    }

    private var inlineMetadataRow: some View {
        HStack(spacing: scaled(8)) {
            authorButton
            Spacer(minLength: scaled(8))
            Text("\(entry.date) · #\(entry.id)")
                .font(.caption2)
                .foregroundColor(secondaryTextColor)
                .lineLimit(1)
        }
    }

    private var dateHeader: some View {
        HStack(spacing: scaled(6)) {
            Image(systemName: "clock")
                .font(.caption2)
            Text(entry.date)
            Text("#\(entry.id)")
            Spacer()
        }
        .font(.caption)
        .foregroundColor(secondaryTextColor)
    }

    private var dateBlock: some View {
        VStack(alignment: .trailing, spacing: scaled(2)) {
            Text(entry.date)
                .font(.caption)
            Text("#\(entry.id)")
                .font(.caption2)
                .opacity(0.7)
        }
        .foregroundColor(secondaryTextColor)
    }

    private var authorButton: some View {
        Button(action: openAuthor) {
            HStack(spacing: presentation.showsAvatar ? scaled(8) : 0) {
                if presentation.showsAvatar, let avatarURL = entry.author.avatarURL {
                    CachedRemoteImage(url: avatarURL)
                        .frame(width: avatarSize, height: avatarSize)
                        .clipShape(Circle())
                }
                Text(entry.author.nick)
                    .font(authorFont)
                    .foregroundColor(themeManager.current.accentColor)
            }
        }
        .buttonStyle(.plain)
        .frame(minHeight: max(32, scaled(32)))
    }

    private var avatarSize: CGFloat {
        scaledAvatar(style.family == .instagram || style.family == .linkedIn ? 30 : 24)
    }

    private var authorFont: Font {
        style.family == .instagram || style.family == .linkedIn
            ? .body.weight(.semibold)
            : .subheadline.weight(.medium)
    }

    private func authorNameButton(font: Font) -> some View {
        Button(action: openAuthor) {
            Text(entry.author.nick)
                .font(font)
                .foregroundColor(themeManager.current.accentColor)
                .lineLimit(1)
        }
        .buttonStyle(.plain)
        .frame(minHeight: max(32, scaled(32)))
    }

    private func avatarOnlyButton(size: CGFloat) -> some View {
        Button(action: openAuthor) {
            entryAvatar(size: size)
        }
        .buttonStyle(.plain)
        .frame(
            width: max(size, minimumActionTarget),
            height: max(size, minimumActionTarget)
        )
    }

    func openAuthor() {
        onNavigate(.profile(username: entry.author.nick))
    }

    private func scaledAvatar(_ size: CGFloat) -> CGFloat {
        size * min(1.35, max(0.95, adaptiveScale))
    }

    @ViewBuilder
    private func entryAvatar(size: CGFloat) -> some View {
        if let avatarURL = entry.author.avatarURL {
            CachedRemoteImage(url: avatarURL)
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            Circle()
                .fill(themeManager.current.accentColor.opacity(0.14))
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: "person.fill")
                        .font(.system(size: size * 0.42))
                        .foregroundColor(themeManager.current.accentColor)
                }
        }
    }

    private var favoriteIconButton: some View {
        favoriteControl {
            Image(systemName: entry.isFavorited ? "star.fill" : "star")
        } count: {
            Text("\(entry.favoriteCount)")
        }
        .font(.caption)
        .foregroundColor(entry.isFavorited ? .yellow : actionButtonColor)
    }

    private var shareButton: some View {
        Button {
            shareItems([entry.shareURL])
        } label: {
            Image(systemName: "square.and.arrow.up")
                .foregroundColor(actionButtonColor)
        }
        .buttonStyle(.plain)
        .frame(width: minimumActionTarget, height: minimumActionTarget)
        .accessibilityLabel(L10n.Entry.shareLink)
    }

    private var moreButton: some View {
        Button {
            showActions = true
        } label: {
            Image(systemName: "ellipsis")
                .foregroundColor(actionButtonColor)
        }
        .buttonStyle(.plain)
        .frame(width: minimumActionTarget, height: minimumActionTarget)
        .accessibilityLabel("daha fazla")
    }

    private var metadataDivider: some View {
        Rectangle()
            .fill(themeManager.current.separatorColor.opacity(0.14))
            .frame(height: 1)
    }

    private var actionDivider: some View {
        Rectangle()
            .fill(themeManager.current.separatorColor.opacity(0.15))
            .frame(height: 1)
            .padding(.horizontal, CGFloat(metrics.horizontalPadding) * systemSpacingScale)
    }

    private var linkedInActionBar: some View {
        HStack(spacing: 0) {
            Button(action: onFavorite) {
                Label("favori", systemImage: entry.isFavorited ? "star.fill" : "star")
                    .foregroundColor(entry.isFavorited ? .yellow : actionButtonColor)
                    .frame(maxWidth: .infinity, minHeight: max(minimumActionTarget, scaled(48)))
            }
            .buttonStyle(.plain)

            if canVote {
                Button(action: onUpvote) {
                    Label(
                        entry.likeCount > 0 ? "oyla \(entry.likeCount)" : "oyla",
                        systemImage: entry.voteState == .upvoted ? "hand.thumbsup.fill" : "hand.thumbsup"
                    )
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundColor(entry.voteState == .upvoted
                            ? themeManager.current.accentColor
                            : actionButtonColor)
                        .frame(maxWidth: .infinity, minHeight: max(minimumActionTarget, scaled(48)))
                }
                .buttonStyle(.plain)

                Button(action: onDownvote) {
                    Label("eksi", systemImage: entry.voteState == .downvoted ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                        .foregroundColor(entry.voteState == .downvoted ? .red : actionButtonColor)
                        .frame(maxWidth: .infinity, minHeight: max(minimumActionTarget, scaled(48)))
                }
                .buttonStyle(.plain)
            } else {
                likeTally
            }

            Button {
                shareItems([entry.shareURL])
            } label: {
                Label("paylaş", systemImage: "square.and.arrow.up")
                    .foregroundColor(actionButtonColor)
                    .frame(maxWidth: .infinity, minHeight: max(minimumActionTarget, scaled(48)))
            }
            .buttonStyle(.plain)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, scaled(6))
    }

    private var redditActionBar: some View {
        HStack(spacing: scaled(12)) {
            favoriteControl {
                Image(systemName: entry.isFavorited ? "star.fill" : "star")
            } count: {
                Text("\(entry.favoriteCount)")
            }
            .foregroundColor(entry.isFavorited ? .yellow : actionButtonColor)

            Button {
                shareItems([entry.shareURL])
            } label: {
                Label("paylaş", systemImage: "square.and.arrow.up")
                    .foregroundColor(actionButtonColor)
            }
            .buttonStyle(.plain)
            .frame(minHeight: minimumActionTarget)

            Spacer()
            moreButton
        }
        .font(.caption.weight(.semibold))
    }

    private var terminalActionBar: some View {
        HStack(spacing: scaled(6)) {
            favoriteControl {
                Text("[★]")
            } count: {
                Text("[\(entry.favoriteCount)]")
            }
            .foregroundColor(entry.isFavorited ? .yellow : actionButtonColor)

            if canVote {
                Button(entry.likeCount > 0 ? "[↑ \(entry.likeCount)]" : "[↑]", action: onUpvote)
                    .foregroundColor(entry.voteState == .upvoted
                        ? themeManager.current.accentColor
                        : actionButtonColor)
                    .frame(minWidth: minimumActionTarget, minHeight: minimumActionTarget)
                Button("[↓]", action: onDownvote)
                    .foregroundColor(entry.voteState == .downvoted ? .red : actionButtonColor)
                    .frame(minWidth: minimumActionTarget, minHeight: minimumActionTarget)
            } else {
                likeTally {
                    Text("[↑ \(entry.likeCount)]")
                        .foregroundColor(actionButtonColor)
                        .frame(minHeight: minimumActionTarget)
                }
            }

            Spacer()
            Button("[share]") {
                shareItems([entry.shareURL])
            }
            .foregroundColor(actionButtonColor)
            .frame(minHeight: minimumActionTarget)
            moreButton
        }
        .buttonStyle(.plain)
        .font(.system(.caption, design: .monospaced).weight(.semibold))
    }

    private var actionBar: some View {
        HStack(spacing: presentation.actionStyle == .standard ? 0 : scaled(4)) {
            favoriteControl(minHeight: actionHeight) {
                Image(systemName: entry.isFavorited ? "star.fill" : "star")
                    .font(.system(size: actionIconSize))
            } count: {
                Text("\(entry.favoriteCount)")
                    .font(.subheadline)
            }
            .foregroundColor(entry.isFavorited ? .yellow : actionButtonColor)

            if canVote {
                Button(action: onUpvote) {
                    HStack(spacing: scaled(5)) {
                        Image(systemName: entry.voteState == .upvoted
                            ? "chevron.up.circle.fill"
                            : "chevron.up")
                            .font(.system(size: actionIconSize, weight: .medium))
                        likeCountText
                            .font(.subheadline)
                    }
                    .foregroundColor(entry.voteState == .upvoted
                        ? themeManager.current.accentColor
                        : actionButtonColor)
                }
                .buttonStyle(.plain)
                .frame(minWidth: max(48, minimumActionTarget), minHeight: actionHeight)
                .accessibilityLabel("şükela")
                .accessibilityValue(likeCountDescription)

                Button(action: onDownvote) {
                    Image(systemName: entry.voteState == .downvoted
                        ? "chevron.down.circle.fill"
                        : "chevron.down")
                        .font(.system(size: actionIconSize, weight: .medium))
                        .foregroundColor(entry.voteState == .downvoted ? .red : actionButtonColor)
                }
                .buttonStyle(.plain)
                .frame(minWidth: max(48, minimumActionTarget), minHeight: actionHeight)
                .accessibilityLabel("çok kötü")
            } else {
                likeTally
            }

            Spacer()

            Button {
                shareItems([entry.shareURL])
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: actionIconSize))
                    .foregroundColor(actionButtonColor)
            }
            .buttonStyle(.plain)
            .frame(minWidth: max(48, minimumActionTarget), minHeight: actionHeight)
            .accessibilityLabel(L10n.Entry.shareLink)

            Button {
                showActions = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: actionIconSize))
                    .foregroundColor(actionButtonColor)
            }
            .buttonStyle(.plain)
            .frame(minWidth: max(48, minimumActionTarget), minHeight: actionHeight)
            .accessibilityLabel("daha fazla")
        }
        .padding(.horizontal, presentation.actionStyle == .quiet
            ? CGFloat(metrics.horizontalPadding) * systemSpacingScale
            : scaled(10))
        .background(
            presentation.actionStyle == .quiet
                ? themeManager.current.cellSecondaryColor.opacity(0.72)
                : Color.clear
        )
        .clipShape(RoundedRectangle(cornerRadius: scaled(14), style: .continuous))
        .padding(.horizontal, presentation.actionStyle == .quiet ? scaled(12) : 0)
        .padding(.bottom, presentation.actionStyle == .quiet ? scaled(12) : 0)
    }

    private var actionHeight: CGFloat {
        max(minimumActionTarget, scaled(presentation.actionStyle == .quiet ? 50 : 46))
    }

    private var actionIconSize: CGFloat {
        scaled(presentation.actionStyle == .compact ? 16 : 17)
    }

    func openInternalLink(_ link: String) async {
        guard let route = Route(internalLink: link) else { return }
        await Task.yield()
        onNavigate(route)
    }

    private var entryURL: String {
        let baseURL = preferences.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(baseURL)/entry/\(entry.id)"
    }

    private var moderationAlertBinding: Binding<Bool> {
        Binding(
            get: { moderationMessage != nil },
            set: { if !$0 { moderationMessage = nil } }
        )
    }

    @MainActor
    private func blockAuthor() async {
        do {
            try await EntryService().blockUser(authorId: entry.authorId)
            moderationMessage = "\(entry.author.nick) engellendi"
        } catch {
            moderationMessage = error.localizedDescription
        }
    }

    private func shareItems(_ items: [Any]) {
        EntrySharing.present(items)
    }

    private func shareEntryScreenshot() {
        EntrySharing.presentScreenshot(of: entry, theme: themeManager.current)
    }
}

// MARK: - HTML Stripping

extension String {
    /// Converts server-provided entry markup to plain text without invoking WebKit.
    ///
    /// Message rows precompute the same representation during parsing. Entry copy
    /// and snapshot actions use this convenience accessor outside SwiftUI's body
    /// evaluation, while sharing the safe Kanna-backed implementation.
    /// The implementation deliberately avoids Foundation's HTML importer because
    /// it may initialize WebKit and spin the main run loop. Keeping this accessor
    /// as a small compatibility layer lets older entry actions share the parser
    /// without exposing rendering details to their callers.
    var strippingHTML: String {
        HTMLPlainText.render(self)
    }
}

// MARK: - Screenshot Renderer

@MainActor
struct EntryScreenshotRenderer {
    let entry: Entry
    let theme: ThemePalette

    func render() -> UIImage? {
        let width: CGFloat = 375
        let contentView = VStack(alignment: .leading, spacing: 12) {
            Text(entry.contentHTML.strippingHTML)
                .font(.system(size: 15))
                .foregroundColor(Color(uiColor: UIColor(theme.entryTextColor)))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(entry.author.nick)
                    .font(.caption.bold())
                    .foregroundColor(theme.accentColor)
                Spacer()
                Text(entry.date)
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            Text(L10n.Entry.watermark(id: entry.id))
                .font(.caption2)
                .foregroundColor(.gray)
        }
        .padding(16)
        .frame(width: width, alignment: .leading)
        .background(theme.cellPrimaryColor)

        let renderer = ImageRenderer(content: contentView)
        renderer.scale = UIScreen.main.scale
        return renderer.uiImage
    }
}
