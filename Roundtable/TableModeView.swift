// Display only | Lists the seats and any names supplied by ContentView.
// The conversation transcript is still a placeholder.

import SwiftUI

struct TableModeView: View {
    let seatNames: [String]

    var body: some View {
        RoundtablePage { _ in
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "text.bubble")
                    .font(.largeTitle)
                    .foregroundStyle(RoundtableStyle.accent)
                    .accessibilityHidden(true)

                PageHeading(title: "Table Mode")

                Text("The conversation transcript will appear here in a future version.")
                    .foregroundStyle(RoundtableStyle.muted)

                if !seatNames.isEmpty {
                    Text("Your seating arrangement")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 8)

                    ForEach(seatNames.indices, id: \.self) { index in
                        if seatNames[index].isEmpty {
                            Text("Seat \(index + 1)")
                        } else {
                            Text("Seat \(index + 1): \(seatNames[index])")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .roundtableNavigationTitle("Table Mode")
    }
}

#Preview {
    NavigationStack {
        TableModeView(seatNames: ["Ella", "", "Daniel", "Sam"])
    }
}
