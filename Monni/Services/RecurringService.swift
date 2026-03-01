import Foundation
import SwiftData

enum RecurringService {
    static func generatePendingTransactions(
        recurringItems: [RecurringTransaction],
        existingTransactions: [ExpenseTransaction],
        referenceDate: Date,
        context: ModelContext
    ) throws {
        let calendar = Calendar.current

        for recurring in recurringItems {
            var cursor = recurring.startDate
            while cursor <= referenceDate {
                let alreadyExists = existingTransactions.contains { tx in
                    tx.categoryId == recurring.categoryId &&
                    abs(tx.amount - recurring.amount) < 0.0001 &&
                    calendar.isDate(tx.date, inSameDayAs: cursor)
                }

                if !alreadyExists {
                    let generated = ExpenseTransaction(
                        amount: recurring.amount,
                        date: cursor,
                        categoryId: recurring.categoryId,
                        note: "Auto-generated"
                    )
                    context.insert(generated)
                }

                if recurring.frequency == .weekly {
                    guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor) else { break }
                    cursor = next
                } else {
                    guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
                    cursor = next
                }
            }
        }

        try context.save()
    }
}
