import Foundation

/// What a background transfer is for. It travels with the task, so it survives a relaunch.
struct OfflineTransferDescriptor: Codable {
    enum Kind: String, Codable {
        case page
        case media
    }

    let kind: Kind
    let topicID: String
    let pageNumber: Int?
    let sourceURL: String?
    let retryCount: Int

    var key: String {
        switch kind {
        case .page: return "\(topicID)|page|\(pageNumber ?? 0)"
        case .media: return "\(topicID)|media|\(sourceURL ?? "")"
        }
    }

    func retrying() -> OfflineTransferDescriptor {
        OfflineTransferDescriptor(
            kind: kind,
            topicID: topicID,
            pageNumber: pageNumber,
            sourceURL: sourceURL,
            retryCount: retryCount + 1
        )
    }
}
