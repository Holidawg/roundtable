// Interactive UI | Draws one mode card and its sample captions.
// When tapped, it sends the selected mode to the parent view.

import SwiftUI

struct ModeCardView: View {
    let mode: ConversationMode
    let selectMode: (ConversationMode) -> Void

    var body: some View {
        Button {
            selectMode(mode)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                ModeIllustration(mode: mode)

                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(mode.title)
                        .font(.title2.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .font(.headline)
                        .foregroundStyle(RoundtableStyle.accent)
                        .accessibilityHidden(true)
                }

                Text(mode.summary)
                    .font(.body)
                Text(mode.bestFor)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(RoundtableStyle.muted)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(RoundtableStyle.ink)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 24)
                    .fill(RoundtableStyle.surface)
                    .strokeBorder(RoundtableStyle.border)
            }
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(mode.title))
        .accessibilityValue(Text("\(Text(mode.summary)) \(Text(mode.bestFor))"))
        .accessibilityAddTraits(.isButton)
    }
}

private struct ModeIllustration: View {
    let mode: ConversationMode

    var body: some View {
        Color.clear
            .aspectRatio(1.85, contentMode: .fit)
            .overlay {
                switch mode {
                case .spatial:
                    Image(decorative: "Meeting")
                        .resizable()
                        .scaledToFill()
                case .table:
                    Image(decorative: "DinnerTable")
                        .resizable()
                        .scaledToFill()
                }
            }
            .overlay(alignment: .topLeading) {
                if mode == .spatial {
                    SampleCaption(text: "How have you been?")
                        .padding(12)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if mode == .spatial {
                    SampleCaption(text: "Really well!")
                        .padding(12)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityHidden(true)
    }
}

private struct SampleCaption: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .foregroundStyle(.white)
            .background(RoundtableStyle.ink, in: Capsule())
    }
}
