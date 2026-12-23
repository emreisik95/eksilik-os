import SwiftUI

struct ExperiencePresetPickerView: View {
    @EnvironmentObject private var preferences: UserPreferences
    @EnvironmentObject private var themeManager: ThemeManager
    @ObservedObject private var experience = ReadingExperienceStore.shared
    @State private var asksAgain = false

    private var controller: ExperienceSetupController {
        ExperienceSetupController(
            preferences: preferences,
            themeManager: themeManager,
            experience: experience
        )
    }

    var body: some View {
        List {
            Section {
                ForEach(ExperiencePreset.allCases) { preset in
                    presetRow(preset)
                }
            } footer: {
                Text("Entry ve başlık listesi görünümü, sekme sırası, tema ve kaydırma hareketleri birlikte değişir. "
                    + "Hepsini sonradan tek tek ayarlayabilirsin.")
                    .settingsFont(baseSize: 12)
                    .foregroundColor(themeManager.current.dateColor)
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)

            if experience.previousSetup != nil {
                Section {
                    Button {
                        controller.undo()
                    } label: {
                        Label("önceki görünümüme dön", systemImage: "arrow.uturn.backward")
                            .settingsFont(baseSize: 17, weight: .medium)
                            .foregroundColor(themeManager.current.accentColor)
                    }
                    .accessibilityIdentifier("experience.undo")
                }
                .listRowBackground(themeManager.current.cellPrimaryColor)
            }

            Section {
                Button {
                    asksAgain = true
                } label: {
                    Label("adım adım kur", systemImage: "wand.and.stars")
                        .settingsFont(baseSize: 17, weight: .medium)
                        .foregroundColor(themeManager.current.accentColor)
                }
                .accessibilityIdentifier("experience.onboarding")
            } footer: {
                Text("İlk açılıştaki soruları yeniden sorar.")
                    .settingsFont(baseSize: 12)
                    .foregroundColor(themeManager.current.dateColor)
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle("alışık olduğun deneyim")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $asksAgain) {
            OnboardingView(skipTitle: "kapat") { asksAgain = false }
        }
    }

    private func presetRow(_ preset: ExperiencePreset) -> some View {
        let isActive = controller.isActive(preset)
        return Button {
            controller.apply(preset)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: preset.systemImage)
                    .font(.title3)
                    .foregroundColor(themeManager.current.accentColor)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.name)
                        .settingsFont(baseSize: 17, weight: .semibold)
                        .foregroundColor(themeManager.current.labelColor)
                    Text(preset.summary)
                        .settingsFont(baseSize: 13)
                        .foregroundColor(themeManager.current.dateColor)
                }
                Spacer(minLength: 8)
                if isActive {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundColor(themeManager.current.accentColor)
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("experience.\(preset.rawValue)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}
