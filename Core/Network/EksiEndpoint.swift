import Foundation

enum EksiEndpoint: Equatable {
    // Topic lists
    case popular
    case popularPage(page: Int)
    case today(page: Int)
    case todayInHistory(year: Int? = nil)
    case events
    case following
    case followingPage(page: Int)
    case followingFavorites(page: Int)
    case latest
    // sorunsal removed - no longer exists on eksisozluk
    case debe
    case kenar
    case caylaklar
    case cop
    case basiboslar
    case advancedSearch(AdvancedSearchQuery, page: Int)

    // Entry viewing
    case topic(slug: String, page: Int?)
    case entry(id: String)
    case topicPopular(slug: String, page: Int?)
    case topicSearch(slug: String, keywords: String)
    case topicByAuthor(slug: String, author: String)
    case topicByDay(slug: String, date: String)
    case topicNice(slug: String)
    case topicDailyNice(slug: String)
    case topicBuddy(slug: String)
    case topicEksiSeyler(slug: String)

    // Entry actions
    case createEntry
    case editEntry(id: String)
    case saveEntryEdit(id: String)
    case deleteEntry
    case favoriteEntry
    case unfavoriteEntry
    case voteEntry
    case removeVote
    case entryUsers(EntryUsers.Kind, entryID: String)
    case topicCreator(topicID: String)
    /// The page of a picture uploaded to the site.
    case imagePage(code: String)

    // Search
    case autocomplete(query: String)
    /// The list of statistics, or one of the pages it links to.
    case statistics(path: String?)

    // Channels
    case channels
    case channelFollow(slug: String)
    case channelUnfollow(slug: String)

    // User
    case profile(username: String)
    case profileEntries(username: String, filter: String, page: Int = 1)
    /// `path` is the profile's own `/takipci/yazar` or `/takip/yazar` link.
    case profileConnections(path: String, page: Int = 1)
    case blockUser
    case profileExtra(ProfileExtraKind, username: String)
    case badges(username: String)
    case relationList(ProfileRelation.Kind, page: Int)
    case addRelation(ProfileRelation.Kind, authorID: String)
    case removeRelation(ProfileRelation.Kind, authorID: String)

    // Messages
    case messages(page: Int?)
    /// Whether there are unread messages or events; pages do not carry this.
    case unreadStatus
    case messageThread(id: String)
    /// Messages before `beforeID`, which the site itself loads over AJAX.
    case olderMessages(threadID: String, beforeID: String)
    case sendMessage
    case replyMessage
    /// The action of a server-rendered message form, kept to `/mesaj/...`.
    case submitMessageForm(path: String)

    // Topic tracking
    case trackTopic(id: String)
    case untrackTopic(id: String)

    // Auth
    case login
    case logout

    // Comment voting
    case commentVote

    var path: String {
        switch self {
        case .popular: return "/basliklar/gundem"
        case .popularPage(let page): return "/basliklar/gundem?p=\(max(1, page))"
        case .today(let page): return "/basliklar/bugun/\(page)"
        case .todayInHistory(let year):
            if let year { return "/basliklar/tarihte-bugun?year=\(year)" }
            return "/basliklar/tarihte-bugun"
        case .events: return "/basliklar/olay"
        case .following: return "/basliklar/takip"
        case .followingPage(let page): return "/basliklar/takipentrymobile?p=\(max(1, page))"
        case .followingFavorites(let page): return "/basliklar/takipfavmobile?p=\(max(1, page))"
        case .latest: return "/basliklar/son"
        case .debe: return "/debe"
        case .kenar: return "/basliklar/kenar"
        case .caylaklar: return "/basliklar/caylaklar/bugun"
        case .cop: return "/cop"
        case .basiboslar: return "/basliklar/basiboslar"
        case .advancedSearch(let query, let page): return query.path(page: page)
        case .topic(let slug, let page):
            if let page { return "/\(slug)?p=\(page)" }
            return "/\(slug)"
        case .entry(let id): return "/entry/\(id)"
        case .topicPopular(let slug, let page):
            if let page { return "/\(slug)?a=popular&p=\(page)" }
            return "/\(slug)?a=popular"
        case .topicSearch(let slug, let keywords): return "/\(slug)?a=find&keywords=\(keywords)"
        case .topicByAuthor(let slug, let author): return "/\(slug)?a=search&author=\(author)"
        case .topicByDay(let slug, let date): return "/\(slug)?day=\(date)"
        case .topicNice(let slug): return "/\(slug)?a=nice"
        case .topicDailyNice(let slug): return "/\(slug)?a=dailynice"
        case .topicBuddy(let slug): return "/\(slug)?a=buddy"
        case .topicEksiSeyler(let slug): return "/\(slug)?a=eksiseyler"
        case .createEntry: return "/entry/ekle"
        case .editEntry(let id), .saveEntryEdit(let id): return "/entry/duzelt/\(id)"
        case .deleteEntry: return "/entry/sil"
        case .favoriteEntry: return "/entry/favla"
        case .unfavoriteEntry: return "/entry/favlama"
        case .voteEntry: return "/entry/vote"
        case .removeVote: return "/entry/removevote"
        case .entryUsers(let kind, _): return "/entry/\(kind.rawValue)"
        case .topicCreator(let id): return "/topic/gettopiccreatorinfo?topicId=\(QueryValueEncoder.encode(id))"
        case .imagePage(let code): return "/img/\(code)"
        case .autocomplete: return "/autocomplete/query"
        case .statistics(let path): return path ?? "/istatistik"
        case .channels: return "/kanallar/m"
        case .channelFollow: return "/kanal/takip-et"
        case .channelUnfollow: return "/kanal/takip-birak"
        case .profile(let username): return "/biri/\(username)"
        case .profileEntries(let username, let filter, let page):
            let ts = Int(Date().timeIntervalSince1970 * 1000)
            return "/\(filter)?nick=\(username)&p=\(page)&_=\(ts)"
        case .profileConnections(let path, let page):
            return Self.profileConnectionsPath(for: path, page: page)
        case .blockUser: return "/userrelation/addrelation"
        case .profileExtra(let kind, let username):
            return "/\(kind.rawValue)?nick=\(QueryValueEncoder.encode(username))"
        case .badges(let username): return "/rozetler/\(QueryValueEncoder.encode(username))"
        case .relationList(let kind, let page):
            return "/relation-list?relationType=\(kind.rawValue)&pageIndex=\(max(1, page))"
        case .addRelation(let kind, let id):
            return "/userrelation/addrelation/\(QueryValueEncoder.encode(id))?r=\(kind.rawValue)"
        case .removeRelation(let kind, let id):
            return "/userrelation/removerelation/\(QueryValueEncoder.encode(id))?r=\(kind.rawValue)"
        case .unreadStatus: return "/top/led"
        case .messages(let page):
            if let page { return "/mesaj?p=\(page)" }
            return "/mesaj"
        case .messageThread(let id): return "/mesaj/\(id)"
        case .olderMessages: return "/message/oldermessages"
        case .sendMessage: return "/mesaj/sendajax"
        case .replyMessage: return "/mesaj/yolla"
        case .submitMessageForm(let path): return path
        case .trackTopic(let id): return "/baslik/takip-et/\(id)"
        case .untrackTopic(let id): return "/baslik/takip-etme/\(id)"
        case .login: return "/giris"
        case .logout: return "/terk"
        case .commentVote: return "/yorum/vote"
        }
    }

    var method: HTTPMethod {
        switch self {
        case .createEntry, .saveEntryEdit, .deleteEntry, .favoriteEntry, .unfavoriteEntry,
             .voteEntry, .removeVote, .blockUser, .sendMessage, .replyMessage, .submitMessageForm, .commentVote,
             .channelFollow, .channelUnfollow, .trackTopic, .untrackTopic,
             .addRelation, .removeRelation:
            return .post
        default:
            return .get
        }
    }

    /// Requests a browser makes as plain documents. When they carry the AJAX
    /// header, the server fails them with HTTP 500 or, for the statistics,
    /// answers with a fragment that lacks the page around it. They go out as
    /// navigations and form submissions would. `/mesaj/sendajax` is the one
    /// message endpoint the site itself calls over AJAX.
    var omitsAjaxHeader: Bool {
        switch self {
        case .followingPage, .followingFavorites, .imagePage, .statistics, .editEntry, .saveEntryEdit,
             .messages, .messageThread, .replyMessage, .submitMessageForm:
            return true
        default:
            return false
        }
    }

    var queryItems: [URLQueryItem]? {
        switch self {
        case .autocomplete(let query):
            return [URLQueryItem(name: "q", value: query)]
        case .entryUsers(_, let entryID):
            return [URLQueryItem(name: "entryId", value: entryID)]
        case .olderMessages(let threadID, let beforeID):
            return [
                URLQueryItem(name: "threadId", value: threadID),
                URLQueryItem(name: "beforeId", value: beforeID),
            ]
        default:
            return nil
        }
    }

    /// The site fills its follow pages from these lists; the pages themselves
    /// arrive empty.
    private static func profileConnectionsPath(for link: String, page: Int) -> String {
        let parts = TopicRequest(link: link).path.split(separator: "/").map(String.init)
        let list = parts.first == "takip" ? "following" : "follower"
        let slug = parts.last ?? ""
        let nick = QueryValueEncoder.encode(slug.removingPercentEncoding ?? slug)
        return "/\(list)?nick=\(nick)&pageIndex=\(max(1, page))"
    }
}

enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
}
