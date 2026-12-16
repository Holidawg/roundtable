// Navigation
// Starts on the welcome screen and tracks which screens are open.
// Decides where to go after each action and passes seat names to Table Mode.

import SwiftUI

struct ContentView: View {
    @State private var path: [Route] = []

    private enum Route: Hashable {
        case chooseMode
        case permissions(ConversationMode)
        case tableOptions
        case seating
        case spatial
        case table([String])
    }

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView { path.append(.chooseMode) }
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .chooseMode:
                        ModeSelectionView { mode in
                            if PermissionManager.missingAccess(for: mode).isEmpty {
                                openAuthorizedMode(mode)
                            } else {
                                path.append(.permissions(mode))
                            }
                        }
                    case .permissions(let mode):
                        PermissionView(mode: mode) {
                            guard path.last == .permissions(mode) else { return }
                            openAuthorizedMode(mode)
                        }
                    case .tableOptions:
                        RoundtablePage { _ in
                            TableSetupOptions {
                                path.append(.seating)
                            } skip: {
                                showMode(.table([]))
                            }
                        }
                        .roundtableNavigationTitle("Table Mode")
                    case .seating:
                        SeatingSetupView { names in
                            guard path.last == .seating else { return }
                            showMode(.table(names))
                        }
                    case .spatial:
                        SpatialModeView()
                    case .table(let names):
                        TableModeView(seatNames: names)
                    }
                }
        }
        .tint(RoundtableStyle.accent)
    }

    private func openAuthorizedMode(_ mode: ConversationMode) {
        showMode(mode == .spatial ? .spatial : .tableOptions)
    }

    private func showMode(_ route: Route) {
        path = [.chooseMode, route]
    }
}

#Preview {
    ContentView()
}
