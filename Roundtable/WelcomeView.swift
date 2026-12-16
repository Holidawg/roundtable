// Interactive UI，shows the welcome illustration and introduction.
// The Get Started button runs the action supplied by ContentView.

import SwiftUI

struct WelcomeView: View {
    let getStarted: () -> Void

    var body: some View {
        RoundtablePage(maxWidth: 1160) { layout in
            let stack = layout.landscape
                ? AnyLayout(HStackLayout(spacing: 48))
                : AnyLayout(VStackLayout(spacing: layout.spacious ? 40 : 24))

            stack {
                WelcomeIllustration()
                    .frame(maxWidth: layout.landscape ? 670 : 760)
                WelcomeIntroduction(getStarted: getStarted)
                    .frame(maxWidth: 440)
            }
        }
        #if os(iOS) || os(visionOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }
}

private struct WelcomeIllustration: View {
    var body: some View {
        Image("DinnerTable")
            .resizable()
            .scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .accessibilityLabel("A group of people sharing dinner around a round table")
    }
}

private struct WelcomeIntroduction: View {
    let getStarted: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "ear.badge.waveform")
                .font(.title)
                .foregroundStyle(RoundtableStyle.accent)
                .accessibilityHidden(true)

            PageHeading(title: "Roundtable")

            Text("Every voice belongs at the table.")
                .font(.title3)
                .foregroundStyle(RoundtableStyle.muted)

            Button("Get Started", action: getStarted)
                .buttonStyle(RoundtableButtonStyle())
                .frame(maxWidth: 360)
                .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
    }
}

#Preview {
    NavigationStack {
        WelcomeView {}
    }
}
