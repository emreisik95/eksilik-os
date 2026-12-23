import AppIntents

/// Every button names the value it leads to, so a repeated tap cannot overshoot.
struct ShowInWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Widget içeriğini değiştir"
    static var isDiscoverable = false

    @Parameter(title: "Alan")
    var slot: String

    @Parameter(title: "Değer")
    var value: Int

    init() {}

    init(slot: String, value: Int) {
        self.slot = slot
        self.value = value
    }

    func perform() async throws -> some IntentResult {
        WidgetChoices.shared.set(value, for: slot)
        return .result()
    }
}

struct RefreshWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Widget'ı yenile"
    static var isDiscoverable = false

    @Parameter(title: "Alan")
    var slot: String

    init() {}

    init(slot: String) {
        self.slot = slot
    }

    func perform() async throws -> some IntentResult {
        WidgetChoices.shared.requestRefresh(slot)
        return .result()
    }
}

struct MarkReadingItemIntent: AppIntent {
    static var title: LocalizedStringResource = "Okuma listesinde işaretle"
    static var isDiscoverable = false

    @Parameter(title: "Başlık")
    var itemID: String

    @Parameter(title: "Okundu")
    var isRead: Bool

    init() {}

    init(itemID: String, isRead: Bool) {
        self.itemID = itemID
        self.isRead = isRead
    }

    func perform() async throws -> some IntentResult {
        WidgetSharedState.shared.setRead(isRead, id: itemID)
        return .result()
    }
}
