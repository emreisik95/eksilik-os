import SwiftUI

struct OnboardingClientStep: View {
    @ObservedObject var model: OnboardingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            OnboardingHeading(
                title: "ekşi'yi daha önce nereden okuyordun?",
                subtitle: "görünümü, sekmeleri ve hareketleri alıştığın gibi kuralım. "
                    + "sonraki adımlarda hepsini değiştirebilirsin."
            )
            .padding(.bottom, 8)

            ForEach(PreviousClient.allCases) { client in
                OnboardingChoiceRow(
                    name: client.name,
                    summary: client.summary,
                    systemImage: client.systemImage,
                    isSelected: model.client == client
                ) {
                    model.choose(client)
                }
                .accessibilityIdentifier("onboarding.client.\(client.rawValue)")
            }
        }
    }
}

struct OnboardingLookStep: View {
    @EnvironmentObject private var preferences: UserPreferences
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            OnboardingHeading(
                title: "nasıl görünsün?",
                subtitle: "bir entry şu an böyle duruyor. dokundukça değişir."
            )

            EntryLayoutPreview(style: preferences.entryLayoutStyle)

            OnboardingCarousel(
                title: "tema",
                items: AppTheme.allCases,
                selection: selectedTheme,
                identifier: "theme",
                label: \.name,
                onSelect: { themeManager.setTheme($0) },
                content: { theme in
                    VStack(spacing: 6) {
                        ThemeSwatch(palette: theme.palette)
                            .frame(width: 70, height: 44)
                        chipName(theme.name)
                    }
                }
            )

            OnboardingCarousel(
                title: "entry düzeni",
                items: EntryLayoutStyle.allCases,
                selection: preferences.entryLayoutStyle,
                identifier: "layout",
                label: \.name,
                onSelect: { preferences.entryLayoutStyle = $0 },
                content: { style in
                    VStack(spacing: 8) {
                        Image(systemName: style.systemImage)
                            .font(.title3)
                            .foregroundColor(themeManager.current.accentColor)
                            .frame(height: 28)
                        chipName(style.name)
                    }
                    .frame(minWidth: 70)
                }
            )

            OnboardingCarousel(
                title: "yazı tipi",
                items: ReadingFont.allCases,
                selection: preferences.readingFont,
                identifier: "font",
                label: \.name,
                onSelect: { preferences.readingFont = $0 },
                content: { font in
                    VStack(spacing: 6) {
                        Text("Aağ")
                            .font(font.font(size: 24))
                            .foregroundColor(themeManager.current.labelColor)
                        chipName(font.name)
                    }
                    .frame(minWidth: 70)
                }
            )

            fontSizeRow
        }
    }

    private var selectedTheme: AppTheme? {
        guard case .builtIn(let theme) = themeManager.selection else { return nil }
        return theme
    }

    private func chipName(_ name: String) -> some View {
        Text(name)
            .settingsFont(baseSize: 12, weight: .medium)
            .foregroundColor(themeManager.current.labelColor)
            .lineLimit(1)
    }

    private var fontSizeRow: some View {
        HStack(spacing: 6) {
            Text("yazı boyutu")
                .settingsFont(baseSize: 17, weight: .semibold)
                .foregroundColor(themeManager.current.labelColor)
            Spacer(minLength: 8)
            sizeButton("textformat.size.smaller", delta: -1, label: "yazıyı küçült")
            Text("\(preferences.selectedFontSize)")
                .settingsFont(baseSize: 17, weight: .semibold)
                .monospacedDigit()
                .foregroundColor(themeManager.current.labelColor)
                .frame(minWidth: 32)
                .accessibilityLabel("yazı boyutu \(preferences.selectedFontSize)")
                .accessibilityIdentifier("onboarding.fontSize")
            sizeButton("textformat.size.larger", delta: 1, label: "yazıyı büyüt")
        }
    }

    private func sizeButton(_ systemImage: String, delta: Int, label: String) -> some View {
        let size = SettingsPresentationPolicy.adjustedFontSize(preferences.selectedFontSize, delta: delta)
        let isAvailable = size != preferences.selectedFontSize
        return Button {
            preferences.selectedFontSize = size
        } label: {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundColor(themeManager.current.accentColor)
                .frame(width: 48, height: 48)
                .onboardingCard(isSelected: false)
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .opacity(isAvailable ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

struct OnboardingUsageStep: View {
    @EnvironmentObject private var preferences: UserPreferences
    @EnvironmentObject private var themeManager: ThemeManager
    @ObservedObject private var experience = ReadingExperienceStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            OnboardingHeading(
                title: "nasıl gezinmek istersin?",
                subtitle: "her şey ayarlarda da duruyor, istediğin zaman dönüp değiştirebilirsin."
            )

            HomeNavigationPreview(style: preferences.homeNavigationStyle)
                .accessibilityHidden(true)

            OnboardingCarousel(
                title: "ana sayfa sekmeleri",
                items: HomeNavigationStyle.allCases,
                selection: preferences.homeNavigationStyle,
                identifier: "navigation",
                label: \.name,
                onSelect: { preferences.homeNavigationStyle = $0 },
                content: { style in
                    VStack(spacing: 8) {
                        Image(systemName: style.systemImage)
                            .font(.title3)
                            .foregroundColor(themeManager.current.accentColor)
                            .frame(height: 28)
                        Text(style.name)
                            .settingsFont(baseSize: 12, weight: .medium)
                            .foregroundColor(themeManager.current.labelColor)
                            .lineLimit(1)
                    }
                    .frame(minWidth: 70)
                }
            )

            Toggle(isOn: $experience.continuousScrolling) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("kesintisiz akış")
                        .settingsFont(baseSize: 17, weight: .semibold)
                        .foregroundColor(themeManager.current.labelColor)
                    Text("sayfa bitince sonraki kendiliğinden gelir")
                        .settingsFont(baseSize: 13)
                        .foregroundColor(themeManager.current.dateColor)
                }
            }
            .tint(themeManager.current.accentColor)
            .padding(16)
            .onboardingCard(isSelected: false)
            .accessibilityIdentifier("onboarding.continuous")

            VStack(alignment: .leading, spacing: 10) {
                Text("entry'yi kaydırınca")
                    .settingsFont(baseSize: 17, weight: .semibold)
                    .foregroundColor(themeManager.current.labelColor)
                    .accessibilityAddTraits(.isHeader)

                ForEach(SwipeChoice.allCases) { choice in
                    OnboardingChoiceRow(
                        name: choice.name,
                        summary: choice.summary,
                        systemImage: choice.systemImage,
                        isSelected: experience.swipes == choice.configuration
                    ) {
                        experience.swipes = choice.configuration
                    }
                    .accessibilityIdentifier("onboarding.swipe.\(choice.rawValue)")
                }
            }
        }
    }
}

/// One row of options that scrolls sideways and opens at the chosen one.
private struct OnboardingCarousel<Item: Identifiable & Equatable, Content: View>: View {
    @EnvironmentObject private var themeManager: ThemeManager

    let title: String
    let items: [Item]
    let selection: Item?
    let identifier: String
    let label: KeyPath<Item, String>
    let onSelect: (Item) -> Void
    @ViewBuilder let content: (Item) -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .settingsFont(baseSize: 17, weight: .semibold)
                .foregroundColor(themeManager.current.labelColor)
                .accessibilityAddTraits(.isHeader)

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(items) { item in
                            option(item)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                // Lets the options run to the edges of the screen.
                .padding(.horizontal, -20)
                .onAppear {
                    if let selection { proxy.scrollTo(selection.id, anchor: .center) }
                }
            }
        }
    }

    private func option(_ item: Item) -> some View {
        let isSelected = item == selection
        return Button {
            onSelect(item)
        } label: {
            content(item)
                .padding(10)
                .onboardingCard(isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .id(item.id)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item[keyPath: label])
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("onboarding.\(identifier).\(item.id)")
    }
}
