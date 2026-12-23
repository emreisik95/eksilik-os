import Foundation

/// Everything a preset changes, and therefore everything undo restores.
struct ExperienceSetup: Codable, Equatable {
    var layout: EntryLayoutStyle
    var navigation: HomeNavigationStyle
    var themeRawValue: Int
    var swipes: EntrySwipeConfiguration
    var continuousScrolling: Bool
    /// Missing from setups saved before these two became part of a preset.
    var topicList: TopicListStyle?
    var homeTabOrder: [String]?
    /// Set while a user-made theme is active; `themeRawValue` is then its fallback.
    var customThemeID: UUID?
}

/// Ready-made setups for people arriving from another Ekşi Sözlük client.
enum ExperiencePreset: String, CaseIterable, Identifiable {
    case eksiApp
    case sukela
    case eksiDeck
    case eksi
    case reading
    case oneHanded

    var id: String { rawValue }

    var name: String {
        switch self {
        case .eksiApp: return "ekşi (resmi uygulama)"
        case .sukela: return "Şükela Reader"
        case .eksiDeck: return "EkşiDeck"
        case .eksi: return "klasik ekşi"
        case .reading: return "kitap gibi"
        case .oneHanded: return "tek el"
        }
    }

    var summary: String {
        switch self {
        case .eksiApp: return "üstte metin sekmeler, ince çizgili liste, yazar ve avatar sağ altta"
        case .sukela: return "zebra liste, sağa yaslı düğmeler, kaydırınca daralan entry"
        case .eksiDeck: return "koyu tema, çizgisiz liste, çerçeveli entry kutuları"
        case .eksi: return "sayfa sayfa okuma, gri yüzey ve alt sekmeler"
        case .reading: return "geniş satırlar, sakin renkler, kaydırma kapalı"
        case .oneHanded: return "yüzen dock ve kaydırarak favori, oy, paylaşım"
        }
    }

    var systemImage: String {
        switch self {
        case .eksiApp: return "drop"
        case .sukela: return "chevron.up.chevron.down"
        case .eksiDeck: return "rectangle.stack"
        case .eksi: return "drop.fill"
        case .reading: return "book.closed"
        case .oneHanded: return "hand.point.up.left"
        }
    }

    /// `current` supplies whatever the preset deliberately leaves alone.
    func setup(keeping current: ExperienceSetup) -> ExperienceSetup {
        var setup = current
        switch self {
        case .eksiApp:
            setup.apply(.eksiApp, .segmentedTop, .light, .standard, .separated)
            setup.leadTabs(with: ["today", "popular", "debe", "following", "caylaklar"])
        case .sukela:
            setup.apply(.sukela, .classicBottom, .light, .collapsing, .striped)
            setup.leadTabs(with: ["popular", "today", "debe", "following"])
        case .eksiDeck:
            setup.apply(.eksiDeck, .classicBottom, .dark, .standard, .plain)
            setup.leadTabs(with: ["kenar", "today", "popular", "debe"])
        case .eksi:
            setup.apply(.classic, .classicBottom, .classic, .standard, .standard)
        case .reading:
            setup.apply(.reader, .menuLauncher, .notebook, .disabled, .standard)
            setup.continuousScrolling = true
        case .oneHanded:
            setup.navigation = .floatingDock
            setup.swipes = .voting
            setup.continuousScrolling = true
        }
        return setup
    }
}

private extension ExperienceSetup {
    /// Page-by-page reading is what every Ekşi client does, so it is the default.
    mutating func apply(
        _ layout: EntryLayoutStyle,
        _ navigation: HomeNavigationStyle,
        _ theme: AppTheme,
        _ swipes: EntrySwipeConfiguration,
        _ topicList: TopicListStyle
    ) {
        self.layout = layout
        self.navigation = navigation
        themeRawValue = theme.rawValue
        customThemeID = nil
        self.swipes = swipes
        self.topicList = topicList
        continuousScrolling = false
    }

    /// Moves the client's tabs to the front. Nothing is hidden: the remaining
    /// tabs follow in the order the user already had.
    mutating func leadTabs(with ids: [String]) {
        homeTabOrder = HomeTabCatalog.normalizedOrder(ids + (homeTabOrder ?? []))
    }
}

/// Reads and writes a setup across the stores that own its parts.
struct ExperienceSetupController {
    let preferences: UserPreferences
    let themeManager: ThemeManager
    let experience: ReadingExperienceStore

    var current: ExperienceSetup {
        let theme = selectedTheme
        return ExperienceSetup(
            layout: preferences.entryLayoutStyle,
            navigation: preferences.homeNavigationStyle,
            themeRawValue: theme.builtIn.rawValue,
            swipes: experience.swipes,
            continuousScrolling: experience.continuousScrolling,
            topicList: experience.topicListStyle,
            homeTabOrder: HomeTabCatalog.normalizedOrder(preferences.homeTabOrder),
            customThemeID: theme.customID
        )
    }

    private var selectedTheme: (builtIn: AppTheme, customID: UUID?) {
        switch themeManager.selection {
        case .builtIn(let theme):
            return (theme, nil)
        case .custom(let id):
            return (themeManager.customThemes.first { $0.id == id }?.baseTheme ?? .dark, id)
        }
    }

    func isActive(_ preset: ExperiencePreset) -> Bool {
        preset.setup(keeping: current) == current
    }

    func apply(_ preset: ExperiencePreset) {
        let before = current
        let target = preset.setup(keeping: before)
        guard target != before else { return }
        experience.previousSetup = before
        write(target)
    }

    /// Starts from `baseline` rather than from what is on screen, so changing
    /// the answer never mixes two presets. No preset restores the baseline.
    func apply(_ preset: ExperiencePreset?, over baseline: ExperienceSetup, earlierUndo: ExperienceSetup?) {
        let target = preset?.setup(keeping: baseline) ?? baseline
        experience.previousSetup = target == baseline ? earlierUndo : baseline
        write(target)
    }

    func undo() {
        guard let previous = experience.previousSetup else { return }
        write(previous)
        experience.previousSetup = nil
    }

    private func write(_ setup: ExperienceSetup) {
        preferences.entryLayoutStyle = setup.layout
        preferences.homeNavigationStyle = setup.navigation
        if let id = setup.customThemeID, themeManager.palette(for: .custom(id)) != nil {
            themeManager.select(.custom(id))
        } else {
            themeManager.setTheme(AppTheme(rawValue: setup.themeRawValue) ?? .dark)
        }
        experience.swipes = setup.swipes
        experience.continuousScrolling = setup.continuousScrolling
        if let topicList = setup.topicList {
            experience.topicListStyle = topicList
        }
        if let homeTabOrder = setup.homeTabOrder {
            preferences.homeTabOrder = homeTabOrder
        }
    }
}
