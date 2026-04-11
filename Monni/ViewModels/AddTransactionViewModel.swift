import Foundation
import SwiftData

@MainActor
final class AddTransactionViewModel: ObservableObject {
    @Published var amountText: String = ""
    @Published var selectedDate: Date = Date()
    @Published var selectedCategoryId: UUID?
    @Published var note: String = ""

    @Published var recurringEnabled: Bool = false
    @Published var recurringFrequency: RecurrenceFrequency = .monthly

    enum ValidationError: Error {
        case invalidAmount
        case missingCategory
    }

    func prefill(with transaction: ExpenseTransaction) {
        amountText = String(format: "%.2f", transaction.amount)
        selectedDate = transaction.date
        selectedCategoryId = transaction.categoryId
        note = transaction.note ?? ""
    }

    func save(editing transaction: ExpenseTransaction?, context: ModelContext) throws {
        guard let amount = Double(amountText.replacingOccurrences(of: ",", with: ".")), amount > 0 else {
            throw ValidationError.invalidAmount
        }
        guard let categoryId = selectedCategoryId else {
            throw ValidationError.missingCategory
        }

        if let transaction {
            try TransactionService.update(
                transaction: transaction,
                amount: amount,
                date: selectedDate,
                categoryId: categoryId,
                note: note,
                context: context
            )
        } else {
            try TransactionService.add(
                amount: amount,
                date: selectedDate,
                categoryId: categoryId,
                note: note,
                isRecurring: recurringEnabled,
                context: context
            )
        }

        if recurringEnabled {
            let recurring = RecurringTransaction(
                amount: amount,
                categoryId: categoryId,
                frequency: recurringFrequency,
                startDate: selectedDate
            )
            context.insert(recurring)
            try context.save()
        }
    }
}
