import SwiftUI

struct SpatialModeView: View {
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @State private var lens: CameraLens = .rear
    #endif
    @State private var unavailable = false

    var body: some View {
        ZStack {
            Color.black
            #if os(iOS)
            SpatialCameraPreview(active: scenePhase == .active, lens: $lens, unavailable: $unavailable)
                .accessibilityLabel(lens == .front ? "Live front camera preview" : "Live rear camera preview")
            if unavailable {
                ContentUnavailableView("Camera unavailable", systemImage: "camera")
            }
            #else
            ContentUnavailableView("Rear camera unavailable", systemImage: "camera")
            #endif
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .roundtableNavigationTitle("Spatial Mode")
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if lens != .front && CameraLens.supportsUltraWide {
                    Button(lens == .ultraWide ? "1×" : "0.5×") {
                        lens = lens == .ultraWide ? .rear : .ultraWide
                    }
                    .accessibilityLabel(lens == .ultraWide ? "Switch to standard camera" : "Switch to ultra-wide camera")
                }

                Button {
                    lens = lens == .front ? .rear : .front
                } label: {
                    Image(systemName: "camera.rotate")
                }
                .accessibilityLabel(lens == .front ? "Switch to rear camera" : "Switch to front camera")
            }
        }
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarBackground(.black, for: .navigationBar)
        .tint(.white)
        #endif
    }
}

#Preview {
    NavigationStack {
        SpatialModeView()
    }
}
