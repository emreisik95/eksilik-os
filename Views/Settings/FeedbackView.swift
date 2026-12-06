import MessageUI
import SwiftUI

struct FeedbackView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.openURL) private var openURL
    @Binding var draft: FeedbackDraft
    private let canSendMail: () -> Bool

    @State private var composer: FeedbackEmail?
    @FocusState private var editing: Bool

    init(
        draft: Binding<FeedbackDraft>,
        canSendMail: @escaping () -> Bool = MFMailComposeViewController.canSendMail
    ) {
        _draft = draft
        self.canSendMail = canSendMail
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label(FeedbackEmail.recipient, systemImage: "envelope")
                    .font(.subheadline)
                    .textSelection(.enabled)
                Text("Mesajın")
                    .font(.headline)
                TextEditor(text: $draft.message)
                    .focused($editing)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 160)
                    .padding(8)
                    .background(themeManager.current.cellPrimaryColor, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("geri bildirim mesajı")
                    .accessibilityIdentifier("feedback.message")
                if let status = draft.status {
                    Text(status.text)
                        .font(.footnote)
                        .accessibilityIdentifier("feedback.status")
                }
                if draft.status == .unavailable || draft.status == .copied {
                    Button("Mesajı kopyala") {
                        UIPasteboard.general.string = draft.message
                        draft.status = .copied
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(themeManager.current.labelColor)
        .tint(themeManager.current.accentColor)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle("geri bildirim")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("E-posta hazırla", action: prepareEmail)
                    .disabled(FeedbackEmail(message: draft.message) == nil)
                    .accessibilityIdentifier("feedback.send")
            }
        }
        .sheet(item: $composer) { email in
            FeedbackMailComposer(email: email) { outcome in
                composer = nil
                draft.finish(outcome)
            }
        }
    }

    private func prepareEmail() {
        guard let email = FeedbackEmail(message: draft.message) else { return }
        editing = false
        draft.status = nil
        if canSendMail() {
            composer = email
        } else if let url = email.mailtoURL {
            openURL(url) { accepted in
                draft.status = accepted ? .openedMailApp : .unavailable
            }
        } else {
            draft.status = .unavailable
        }
    }

}
