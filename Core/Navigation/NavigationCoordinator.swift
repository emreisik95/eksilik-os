import SwiftUI

@MainActor
final class NavigationCoordinator: ObservableObject {
    @Published var path = NavigationPath()

    func push(_ route: Route) {
        path.append(route)
    }

    func show(_ route: Route) {
        path = NavigationPath([route])
    }

    func pop() {
        if !path.isEmpty {
            path.removeLast()
        }
    }

    func popToRoot() {
        path = NavigationPath()
    }
}

struct RouteNavigationStack<Content: View>: View {
    @StateObject private var coordinator: NavigationCoordinator
    private let content: Content

    init(coordinator: NavigationCoordinator? = nil, @ViewBuilder content: () -> Content) {
        _coordinator = StateObject(wrappedValue: coordinator ?? NavigationCoordinator())
        self.content = content()
    }

    var body: some View {
        let onNavigate = coordinator.push
        NavigationStack(path: $coordinator.path) {
            content.navigationDestination(for: Route.self) { route in
                destinationView(for: route, onNavigate: onNavigate)
                    .id(route)
            }
        }
        .environment(\.openRoute, onNavigate)
    }
}

struct RouteNavigationSplitView<Sidebar: View, Detail: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject private var themeManager: ThemeManager
    @ObservedObject var coordinator: NavigationCoordinator
    @State private var visibility: NavigationSplitViewVisibility = .all
    @State private var availableWidth: CGFloat = 740
    @ViewBuilder var sidebar: () -> Sidebar
    @ViewBuilder var detail: () -> Detail

    var body: some View {
        navigation
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width in
                guard width.isFinite, width > 0 else { return }
                availableWidth = width
            })
    }

    @ViewBuilder
    private var navigation: some View {
        if horizontalSizeClass == .regular {
            NavigationSplitView(columnVisibility: $visibility) {
                sidebarColumn
            } detail: {
                detailColumn
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            RouteNavigationStack(coordinator: coordinator, content: sidebar)
        }
    }

    private var sidebarColumn: some View {
        let widths = SidebarColumnWidths(availableWidth: availableWidth)
        return sidebar()
            .environment(\.openSidebarRoute, coordinator.show)
            .environment(\.openRoute, coordinator.show)
            .navigationSplitViewColumnWidth(min: widths.minimum, ideal: widths.ideal, max: widths.maximum)
    }

    private var detailColumn: some View {
        RouteNavigationStack(coordinator: coordinator) {
            detail().background(themeManager.current.backgroundColor.ignoresSafeArea())
        }
    }
}

private struct OpenSidebarRouteKey: EnvironmentKey {
    static let defaultValue: (@MainActor (Route) -> Void)? = nil
}

private extension EnvironmentValues {
    var openSidebarRoute: (@MainActor (Route) -> Void)? {
        get { self[OpenSidebarRouteKey.self] }
        set { self[OpenSidebarRouteKey.self] = newValue }
    }
}

struct RouteLink<Label: View>: View {
    @Environment(\.openSidebarRoute) private var openSidebarRoute
    let route: Route
    @ViewBuilder var label: () -> Label

    var body: some View {
        if let openSidebarRoute {
            Button {
                openSidebarRoute(route)
            } label: {
                label()
            }
        } else {
            NavigationLink(value: route, label: label)
        }
    }
}

struct SidebarColumnWidths {
    let maximum: CGFloat
    var minimum: CGFloat { min(250, maximum) }
    var ideal: CGFloat { min(315, maximum) }

    init(availableWidth: CGFloat) {
        maximum = availableWidth / 2
    }
}
