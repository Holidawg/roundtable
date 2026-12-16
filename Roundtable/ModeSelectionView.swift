// UI + mode definitions | Defines the two conversation modes and displays their cards.
// Passes the parent's selection action to each card.

import SwiftUI

enum ConversationMode: Hashable {
    case spatial
    case table

    var title: LocalizedStringKey {
        switch self {
        case .spatial: "Spatial Mode"
        case .table: "Table Mode"
        }
    }

    var summary: LocalizedStringKey {
        switch self {
        case .spatial: "See live captions alongside the people speaking."
        case .table: "Follow conversations with speaker-labelled live captions."
        }
    }

    var bestFor: LocalizedStringKey {
        switch self {
        case .spatial: "Best for face-to-face conversations."
        case .table: "Best for group meals and gatherings."
        }
    }
}

struct ModeSelectionView: View {
    let selectMode: (ConversationMode) -> Void

    var body: some View {
        RoundtablePage(maxWidth: 1140) { layout in
            let stack = layout.landscape
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 28))
                : AnyLayout(VStackLayout(spacing: layout.spacious ? 24 : 16))

            VStack(alignment: .leading, spacing: layout.spacious ? 32 : 24) {
                PageHeading(title: "Choose your experience")
                stack {
                    ModeCardView(mode: .spatial, selectMode: selectMode)
                    ModeCardView(mode: .table, selectMode: selectMode)
                }
            }
            .frame(maxWidth: layout.landscape ? .infinity : 640, alignment: .leading)
        }
        .roundtableNavigationTitle("Experiences")
    }
}

#Preview {
    NavigationStack {
        ModeSelectionView { _ in }
    }
}
