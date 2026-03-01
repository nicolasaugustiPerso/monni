import SwiftUI

struct TransactionRowView: View {
    let transaction: ExpenseTransaction
    let category: Category?

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: category?.color ?? "#999999").opacity(0.2))
                    .frame(width: 36, height: 36)
                CategoryIconView(icon: category?.icon ?? "questionmark", color: Color(hex: category?.color ?? "#999999"), size: 14)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(category?.name ?? "Unknown")
                    .font(.headline)
                Text(transaction.note ?? MonniFormatters.shortDate.string(from: transaction.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(MonniFormatters.currency.string(from: NSNumber(value: transaction.amount)) ?? "0")
                .font(.headline)
        }
        .padding(.vertical, 4)
    }
}
