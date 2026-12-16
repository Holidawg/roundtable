// UI + permission handling | Explains which permissions the selected mode needs.
// Calls PermissionManager and shows next steps based on the result.

import SwiftUI
#if os(iOS) || os(visionOS)
import UIKit
#endif

struct PermissionView: View {
    let mode: ConversationMode
    let continueToMode: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var missingAccess: [PermissionManager.Status] = [.notDetermined]
    @State private var isRequesting = false

    var body: some View {
        RoundtablePage { _ in
            VStack(alignment: .leading, spacing: 24) { // filter between camera and microphone
                PageHeading(title: mode == .spatial ? "Camera and microphone" : "Microphone access")

                if mode == .spatial {
                    PermissionExplanation( // create new permissionexplanation object. defined below
                        title: "Camera",
                        detail: "The camera lets Roundtable place captions near the person speaking.",
                        icon: "camera"
                    )
                }

                PermissionExplanation(
                    title: "Microphone",
                    detail: "The microphone lets Roundtable turn the conversation into captions.",
                    icon: "mic"
                )

                if missingAccess.contains(.restricted) {
                    Text("Access is restricted on this device. You can go back to choose another experience.")
                } else if missingAccess.contains(.denied) {
                    DeniedPermissionsView(mode: mode)
                } else if isRequesting || missingAccess.isEmpty {
                    ProgressView()
                } else {
                    Button(mode == .spatial ? "Allow camera and microphone" : "Allow microphone") {
                        requestAccess()
                    }
                    .buttonStyle(RoundtableButtonStyle())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .roundtableNavigationTitle(mode.title)
        .task(id: scenePhase) {
            guard scenePhase == .active, !isRequesting else { return }
            refreshAccess()
        }
    }

    private func refreshAccess() {
        missingAccess = PermissionManager.missingAccess(for: mode)
        if missingAccess.isEmpty {
            continueToMode()
        }
    }

    private func requestAccess() {
        guard !isRequesting else { return }
        isRequesting = true
        Task {
            await PermissionManager.requestAccess(for: mode)
            isRequesting = false
            refreshAccess()
        }
    }
}

private struct PermissionExplanation: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(RoundtableStyle.accent)
            Text(detail)
                .foregroundStyle(RoundtableStyle.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DeniedPermissionsView: View {
    let mode: ConversationMode
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Access is off")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            #if os(iOS) || os(visionOS)
            Text(mode == .spatial
                 ? "Open Settings, find Roundtable, and allow Camera and Microphone. Then return here."
                 : "Open Settings, find Roundtable, and allow Microphone. Then return here.")

            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            .buttonStyle(RoundtableButtonStyle())
            #else
            Text(mode == .spatial
                 ? "In System Settings, open Privacy & Security and allow Roundtable under Camera and Microphone."
                 : "In System Settings, open Privacy & Security and allow Roundtable under Microphone.")
            #endif
        }
    }
}

struct TableSetupOptions: View {
    let configure: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Seating is optional")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            Button("Configure seating", action: configure)
                .buttonStyle(RoundtableButtonStyle())

            Button("Skip seating setup", action: skip)
                .buttonStyle(RoundtableButtonStyle(secondary: true))
        }
    }
}

#Preview("Spatial permissions") {
    NavigationStack {
        PermissionView(mode: .spatial, continueToMode: {})
    }
}

#Preview("Table permissions") {
    NavigationStack {
        PermissionView(mode: .table, continueToMode: {})
    }
}
