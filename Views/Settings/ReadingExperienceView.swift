import SwiftUI

struct ReadingExperienceView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @ObservedObject private var experience = ReadingExperienceStore.shared
    @ObservedObject private var history = ReadingHistoryStore.shared
    @State private var asksToClear = false

    var body: some View {
        Form {
            Section {
                toggle(
                    "kesintisiz akış",
                    "sayfa sonunda sonraki sayfa kendiliğinden gelir",
                    $experience.continuousScrolling
                )
                toggle("kaldığın yeri öner", "başlığa dönünce son okuduğun sayfayı göster", $experience.offersResume)
                toggle("okunanları soluklaştır", "açtığın başlıkları listede ayırt et", $experience.dimsReadTopics)
                Picker(selection: $experience.topicListStyle) {
                    ForEach(TopicListStyle.allCases) { style in
                        Text(style.name).tag(style)
                    }
                } label: {
                    Text("başlık listesi")
                        .settingsFont(baseSize: 17)
                        .foregroundColor(themeManager.current.labelColor)
                }
                .pickerStyle(.menu)
                .tint(themeManager.current.accentColor)
            } header: {
                header("okuma")
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)

            Section {
                picker("tam kaydırma", $experience.swipes.leadingPrimary)
                picker("ikinci düğme", $experience.swipes.leadingSecondary)
            } header: {
                header(EntrySwipeEdge.leading.title)
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)

            Section {
                picker("tam kaydırma", $experience.swipes.trailingPrimary)
                picker("ikinci düğme", $experience.swipes.trailingSecondary)
            } header: {
                header(EntrySwipeEdge.trailing.title)
            } footer: {
                Text("Favori, oy ve engelleme yalnızca giriş yapınca görünür. Engelleme her zaman onay ister.")
                    .settingsFont(baseSize: 12)
                    .foregroundColor(themeManager.current.dateColor)
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)

            Section {
                Button("okuma geçmişini temizle", role: .destructive) { asksToClear = true }
                    .settingsFont(baseSize: 17)
                    .disabled(history.records.isEmpty)
            } footer: {
                Text("Geçmiş yalnızca bu cihazda tutulur ve çıkış yapınca silinir.")
                    .settingsFont(baseSize: 12)
                    .foregroundColor(themeManager.current.dateColor)
            }
            .listRowBackground(themeManager.current.cellPrimaryColor)
        }
        .scrollContentBackground(.hidden)
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .navigationTitle("okuma ve hareketler")
        .navigationBarTitleDisplayMode(.inline)
        .alert("okuma geçmişi silinsin mi?", isPresented: $asksToClear) {
            Button("sil", role: .destructive) { history.clear() }
            Button("vazgeç", role: .cancel) {}
        }
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .settingsFont(baseSize: 13, weight: .semibold)
            .foregroundColor(themeManager.current.dateColor)
            .textCase(nil)
    }

    private func toggle(_ title: String, _ subtitle: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .settingsFont(baseSize: 17)
                    .foregroundColor(themeManager.current.labelColor)
                Text(subtitle)
                    .settingsFont(baseSize: 12)
                    .foregroundColor(themeManager.current.dateColor)
            }
        }
        .tint(themeManager.current.accentColor)
    }

    private func picker(_ title: String, _ value: Binding<EntrySwipeAction>) -> some View {
        Picker(selection: value) {
            ForEach(EntrySwipeAction.allCases) { action in
                Label(action.name, systemImage: action.systemImage).tag(action)
            }
        } label: {
            Text(title)
                .settingsFont(baseSize: 17)
                .foregroundColor(themeManager.current.labelColor)
        }
        .pickerStyle(.menu)
        .tint(themeManager.current.accentColor)
    }
}
