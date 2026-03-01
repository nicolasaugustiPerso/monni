import SwiftUI

struct MonthSwitcherView: View {
    let month: Date
    let previousAction: () -> Void
    let nextAction: () -> Void

    var body: some View {
        HStack {
            Button(action: previousAction) {
                Image(systemName: "chevron.left")
            }
            Spacer()
            Text(MonniFormatters.monthYear.string(from: month))
                .font(.headline)
            Spacer()
            Button(action: nextAction) {
                Image(systemName: "chevron.right")
            }
        }
        .buttonStyle(.plain)
    }
}
