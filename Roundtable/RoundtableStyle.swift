// CSS equivalent
// Shared UI styling
// Defines colors, page layouts, headings and button styles used across Roundtable's screens.

import SwiftUI

enum RoundtableStyle {
    static let background = Color(red: 0.98, green: 0.96, blue: 0.92)
    static let surface = Color(red: 1, green: 0.99, blue: 0.97)
    static let ink = Color(red: 0.19, green: 0.15, blue: 0.12)
    static let muted = Color(red: 0.35, green: 0.29, blue: 0.24)
    static let accent = Color(red: 0.46, green: 0.24, blue: 0.18)
    static let border = Color(red: 0.83, green: 0.76, blue: 0.69)
    static let clay = Color(red: 0.94, green: 0.87, blue: 0.81)
}

struct PageLayout {
    let size: CGSize
    let accessibilitySize: Bool

    var spacious: Bool { size.width >= 700 && size.height >= 550 }
    var columns: Bool { size.width >= 700 && !accessibilitySize }
    var landscape: Bool { columns && size.width > size.height }
}

struct RoundtablePage<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var maxWidth: CGFloat = 660
    @ViewBuilder let content: (PageLayout) -> Content

    var body: some View {
        GeometryReader { proxy in
            let layout = PageLayout(size: proxy.size, accessibilitySize: dynamicTypeSize.isAccessibilitySize)
            ScrollView {
                content(layout)
                    .frame(maxWidth: maxWidth)
                    .padding(layout.spacious ? 40 : 24)
                    .frame(maxWidth: .infinity, minHeight: layout.spacious ? proxy.size.height : 0)
            }
        }
        .background(RoundtableStyle.background.ignoresSafeArea())
        .foregroundStyle(RoundtableStyle.ink)
        .environment(\.colorScheme, .light)
        #if os(iOS) || os(visionOS)
        .toolbarBackground(RoundtableStyle.background, for: .navigationBar)
        .toolbarColorScheme(.light, for: .navigationBar)
        #endif
    }
}

extension View {
    func roundtableNavigationTitle(_ title: LocalizedStringKey) -> some View {
        navigationTitle(title)
        #if os(iOS) || os(visionOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

struct RoundtableButtonStyle: ButtonStyle {
    var secondary = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(secondary ? RoundtableStyle.accent : Color.white)
            .background {
                RoundedRectangle(cornerRadius: 15)
                    .fill(secondary ? RoundtableStyle.surface : RoundtableStyle.accent)
                    .strokeBorder(secondary ? RoundtableStyle.border : Color.clear)
            }
            .opacity(isEnabled && !configuration.isPressed ? 1 : 0.65)
    }
}

struct PageHeading: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.system(.largeTitle, design: .serif).weight(.semibold))
            .accessibilityAddTraits(.isHeader)
    }
}
