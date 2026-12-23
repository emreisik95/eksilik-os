import SwiftUI

extension ProfileView {
    var profileShareURL: URL? {
        let nick = viewModel.profile?.nick ?? ""
        let slug = (nick.isEmpty ? viewModel.username : nick).replacingOccurrences(of: " ", with: "-")
        return URL(string: "https://eksisozluk.com/biri/")?.appendingPathComponent(slug)
    }

    var profileActionsMenu: some View {
        Menu {
            PageShareButtons(url: profileShareURL, shareTitle: "profili paylaş")

            let relations = manageableRelations
            if !relations.isEmpty {
                Divider()
                ForEach(relations) { relation in
                    Button(role: relation.kind == .block && !relation.isActive ? .destructive : nil) {
                        request(relation)
                    } label: {
                        Label(relation.actionTitle, systemImage: relation.kind.systemImage)
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("profil seçenekleri")
    }

    @ViewBuilder
    func followButton(_ profile: UserProfile) -> some View {
        if session.isLoggedIn, let relation = profile.relations.first(where: { $0.kind == .follow }) {
            Button {
                request(relation)
            } label: {
                HStack(spacing: 8) {
                    if viewModel.changingRelation == .follow {
                        ProgressView()
                    } else {
                        Image(systemName: relation.isActive ? "checkmark" : relation.kind.systemImage)
                    }
                    Text(relation.isActive ? "takip ediliyor" : relation.kind.addTitle)
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundColor(relation.isActive ? themeManager.current.accentColor : .white)
                .background(
                    themeManager.current.accentColor.opacity(relation.isActive ? 0.14 : 1),
                    in: RoundedRectangle(cornerRadius: 14)
                )
                .contentShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.changingRelation != nil)
            .accessibilityHint(relation.isActive ? relation.kind.removeTitle : "")
        }
    }

    func profileExtraLinks(_ profile: UserProfile) -> some View {
        let username = profile.nick.isEmpty ? viewModel.username : profile.nick
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                extraLink("rozetler", systemImage: "rosette", route: .badges(username: username))
                ForEach(ProfileExtraKind.allCases) { kind in
                    extraLink(
                        kind.title,
                        systemImage: kind.systemImage,
                        route: .profileExtra(kind: kind, username: username)
                    )
                }
            }
        }
    }

    private func extraLink(_ title: String, systemImage: String, route: Route) -> some View {
        RouteLink(route: route) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.medium))
                .foregroundColor(themeManager.current.labelColor)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(themeManager.current.cellPrimaryColor, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Following has its own button; leaving a relation needs no second question.
    private func request(_ relation: ProfileRelation) {
        if relation.kind == .follow || relation.isActive {
            Task { await viewModel.toggleRelation(relation.kind) }
        } else {
            relationToConfirm = relation.kind
        }
    }

    private var manageableRelations: [ProfileRelation] {
        guard session.isLoggedIn else { return [] }
        return (viewModel.profile?.relations ?? []).filter { $0.kind != .follow }
    }
}

struct ProfileRelationAlerts: ViewModifier {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var relationToConfirm: ProfileRelation.Kind?

    func body(content: Content) -> some View {
        content
            .alert(
                "\(viewModel.profile?.nick ?? viewModel.username): \(relationToConfirm?.addTitle ?? "")",
                isPresented: Binding(
                    get: { relationToConfirm != nil },
                    set: { if !$0 { relationToConfirm = nil } }
                ),
                presenting: relationToConfirm
            ) { kind in
                Button(kind.addTitle, role: .destructive) {
                    Task { await viewModel.toggleRelation(kind) }
                }
                Button(L10n.Entry.cancel, role: .cancel) {}
            } message: { _ in
                Text("istediğin zaman aynı menüden geri alabilirsin.")
            }
            .alert("işlem yapılamadı", isPresented: Binding(
                get: { viewModel.actionError != nil },
                set: { if !$0 { viewModel.actionError = nil } }
            )) {
                Button("tamam", role: .cancel) {}
            } message: {
                Text(viewModel.actionError ?? "")
            }
    }
}
