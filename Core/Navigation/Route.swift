import Foundation

enum Route: Hashable {
    case topicList(link: String, title: String)
    case entryList(link: String, title: String)
    case entryById(id: String)
    case topicFeed(source: String)
    case profile(username: String)
    case profileConnections(path: String, title: String)
    case profileExtra(kind: ProfileExtraKind, username: String)
    case badges(username: String)
    case advancedSearch
    case advancedSearchResults(AdvancedSearchQuery)
    case statistics(path: String?, title: String)
    case messageList
    case messageThread(link: String, title: String)
    case seylerArticle(url: String, title: String)
    case composeEntry(topicLink: String)
    case editEntry(id: String)
    case composeMessage(recipient: String, subject: String, threadID: String?)
    case entryUsers(EntryUsers.Kind, entryID: String)
    case offlineLibrary
    case offlineTopic(id: String, title: String)
    case settings
    case themePicker
    case blockedTopics
    case login
    case webPage(url: String, title: String)
}
