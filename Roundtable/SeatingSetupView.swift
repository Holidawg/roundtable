// UI + form logic | Tracks the seat count and names as the user edits them.
// Trims extra whitespace and passes the selected seats' names back on Continue.

import Foundation
import SwiftUI

struct SeatingSetupView: View {
    let save: ([String]) -> Void

    @State private var seatCount = 4
    @State private var seatNames = Array(repeating: "", count: 12) // an array of 12 blank chars

    var body: some View {
        RoundtablePage(maxWidth: 900) { layout in
            VStack(alignment: .leading, spacing: 20) {
                PageHeading(title: "Set up your table")

                Text("Start with any seat and move clockwise. You can leave names blank.")
                    .foregroundStyle(RoundtableStyle.muted)

                Stepper("Seats: \(seatCount)", value: $seatCount, in: 2...12)
                    .frame(minHeight: 48)

                let column = GridItem(.flexible(), spacing: 24, alignment: .top)
                LazyVGrid(columns: Array(repeating: column, count: layout.columns ? 2 : 1), spacing: 20) {
                    ForEach(1...seatCount, id: \.self) { seat in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Seat \(seat)")
                                .font(.headline)
                                .accessibilityHidden(true)
                            TextField("Name", text: $seatNames[seat - 1])
                                .accessibilityLabel("Name for seat \(seat)")
                                .padding(12)
                                .frame(minHeight: 48)
                                .background(RoundtableStyle.surface, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }

                Button("Continue to Table Mode") {
                    save(seatNames.prefix(seatCount).map {
                        $0.trimmingCharacters(in: .whitespacesAndNewlines) // trim whitespace
                    })
                }
                .buttonStyle(RoundtableButtonStyle())
            }
        }
        .roundtableNavigationTitle("Seating")
    }
}

#Preview {
    NavigationStack {
        SeatingSetupView { _ in }
    }
}
