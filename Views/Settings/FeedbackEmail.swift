import Foundation
import MessageUI
import SwiftUI

struct FeedbackEmail: Identifiable {
    static let recipient = "eksilik@emreisik.dev"
    static let subject = "ek$ilik • geri bildirim"

    let body: String
    var id: String { body }

    init?(message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        body = trimmed
    }

    var mailtoURL: URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = Self.recipient
        let lines = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        components.queryItems = [
            URLQueryItem(name: "subject", value: Self.subject),
            URLQueryItem(name: "body", value: lines.replacingOccurrences(of: "\n", with: "\r\n")),
        ]
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }
}

enum FeedbackMailOutcome: Equatable {
    case cancelled, saved, queued, failed

    init(result: MFMailComposeResult, error: Error?) {
        guard error == nil else {
            self = .failed
            return
        }
        switch result {
        case .cancelled: self = .cancelled
        case .saved: self = .saved
        case .sent: self = .queued
        case .failed: self = .failed
        @unknown default: self = .failed
        }
    }
}

struct FeedbackDraft {
    var message = "" {
        didSet { status = nil }
    }
    var status: Status?

    enum Status: Equatable {
        case queued, saved, failed, openedMailApp, unavailable, copied

        var text: String {
            switch self {
            case .queued: return "E-posta, gönderilmek üzere Mail’e verildi."
            case .saved: return "Taslak Mail’e kaydedildi."
            case .failed: return "E-posta gönderilemedi. Tekrar deneyebilirsin."
            case .openedMailApp: return "E-postayı göndermek için posta uygulamanda onayla."
            case .unavailable:
                return "E-posta uygulaması açılamadı. Mesajını kopyalayıp yukarıdaki adrese gönderebilirsin."
            case .copied: return "Mesaj kopyalandı."
            }
        }
    }

    mutating func finish(_ outcome: FeedbackMailOutcome) {
        switch outcome {
        case .queued:
            message = ""
            status = .queued
        case .saved: status = .saved
        case .failed: status = .failed
        case .cancelled: status = nil
        }
    }
}

struct FeedbackMailComposer: UIViewControllerRepresentable {
    let email: FeedbackEmail
    let onFinish: (FeedbackMailOutcome) -> Void

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.setToRecipients([FeedbackEmail.recipient])
        controller.setSubject(FeedbackEmail.subject)
        controller.setMessageBody(email.body, isHTML: false)
        controller.mailComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: (FeedbackMailOutcome) -> Void

        init(onFinish: @escaping (FeedbackMailOutcome) -> Void) {
            self.onFinish = onFinish
        }

        func mailComposeController(
            _ controller: MFMailComposeViewController,
            didFinishWith result: MFMailComposeResult,
            error: Error?
        ) {
            onFinish(FeedbackMailOutcome(result: result, error: error))
        }
    }
}
