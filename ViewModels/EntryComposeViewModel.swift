import Foundation

@MainActor
final class EntryComposeViewModel: ObservableObject {
    @Published var content: String {
        didSet {
            guard content != editForm?.content else {
                draftStore.clear(for: topicLink)
                lastDraftSavedAt = nil
                return
            }
            draftStore.save(content, for: topicLink)
            lastDraftSavedAt = content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : Date()
        }
    }
    @Published var topicTitle = ""
    @Published var isLoadingForm = false
    @Published var isSubmitting = false
    @Published var error: String?
    @Published var isSubmitted = false
    @Published private(set) var isFormReady = false
    @Published private(set) var lastDraftSavedAt: Date?

    private let entryService: EntryService
    private let draftStore: EntryDraftStore
    private var token = ""
    private var formTitle = ""
    private var formId = ""
    private var returnURL = ""
    private var editForm: EntryEditForm?

    let topicLink: String
    private let editedEntryID: String?

    var isEditing: Bool { editedEntryID != nil }

    /// Whether the text differs from the entry as it stands on the site.
    var canRevert: Bool {
        guard let editForm else { return false }
        return content != editForm.content
    }

    var canSubmit: Bool {
        isFormReady
            && !isSubmitting
            && (!isEditing || canRevert)
            && !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(
        topicLink: String,
        editing editedEntryID: String? = nil,
        draftStore: EntryDraftStore = .shared,
        entryService: EntryService = EntryService()
    ) {
        self.entryService = entryService
        self.topicLink = topicLink
        self.editedEntryID = editedEntryID
        self.draftStore = draftStore
        let draft = draftStore.load(for: topicLink) ?? ""
        content = draft
        lastDraftSavedAt = draft.isEmpty ? nil : Date()
    }

    convenience init(
        editing entryID: String,
        draftStore: EntryDraftStore = .shared,
        entryService: EntryService = EntryService()
    ) {
        self.init(
            topicLink: "entry/duzelt/\(entryID)",
            editing: entryID,
            draftStore: draftStore,
            entryService: entryService
        )
    }

    /// Drops the changes and goes back to the entry as the site has it.
    func revert() {
        guard let editForm else { return }
        content = editForm.content
    }

    func loadForm() async {
        guard !isFormReady, !isLoadingForm else { return }
        isLoadingForm = true
        error = nil
        defer { isLoadingForm = false }

        do {
            if let editedEntryID {
                guard let form = try await entryService.fetchEditForm(entryID: editedEntryID) else {
                    error = "bu entry düzenlenemiyor"
                    return
                }
                editForm = form
                topicTitle = form.title
                if lastDraftSavedAt == nil || content == form.content { content = form.content }
                isFormReady = true
                return
            }
            guard let fields = try await entryService.fetchEntryFormFields(link: topicLink) else {
                error = "entry formu yüklenemedi"
                return
            }
            token = fields.token
            formTitle = fields.title
            formId = fields.id
            returnURL = fields.returnURL
            topicTitle = fields.title
            isFormReady = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    func submit() async {
        guard !isSubmitting else { return }
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            error = "entry boş olamaz"
            return
        }
        guard isFormReady else {
            error = "entry formu henüz hazır değil"
            return
        }

        isSubmitting = true
        error = nil
        defer { isSubmitting = false }

        do {
            if let editForm {
                try await entryService.saveEdit(editForm, content: content)
            } else {
                try await entryService.createEntry(
                    content: content,
                    title: formTitle,
                    returnURL: returnURL,
                    id: formId,
                    token: token
                )
            }
            draftStore.clear(for: topicLink)
            isSubmitted = true
            if let editedEntryID {
                NotificationCenter.default.post(name: .entryEdited, object: editedEntryID)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func insert(_ replacement: String, at selection: NSRange) -> NSRange {
        let mutation = EntryFormatting.insert(replacement, into: content, selection: selection)
        content = mutation.text
        return mutation.selection
    }
}

extension Notification.Name {
    /// Posted with the entry id as `object` once an edit is saved.
    static let entryEdited = Notification.Name("entryEdited")
}
