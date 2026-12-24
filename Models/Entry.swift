import Foundation

struct Entry: Identifiable {
    let id: String
    var contentHTML: String
    let author: Author
    var date: String
    var favoriteCount: Int
    var isFavorited: Bool
    var voteState: VoteState
    let authorId: String
    var imageURLs: [String]
    var parsedContent: NSAttributedString?
    /// Set when the entry was also turned into an ekşi şeyler story.
    var seylerSlug: String?
    var likeCount = 0
    /// What the site lets the signed-in user do with it.
    var canEdit = false
    var canDelete = false

    enum VoteState {
        case none, upvoted, downvoted

        /// How the like count moves when the vote changes from this one.
        func likeDelta(to next: VoteState) -> Int {
            (next == .upvoted ? 1 : 0) - (self == .upvoted ? 1 : 0)
        }

        /// The signed-in user's own vote, as the page marks it.
        init(isLiked: String?, isDisliked: String?) {
            if isLiked == "true" {
                self = .upvoted
            } else if isDisliked == "true" {
                self = .downvoted
            } else {
                self = .none
            }
        }
    }

    var shareURL: String {
        "https://eksisozluk.com/entry/\(id)"
    }
}
