import Foundation
import SwiftData

enum TransactionService {
    static func add(
        amount: Double,
        date: Date,
        categoryId: UUID,
        note: String?,
        isRecurring: Bool = false,
        context: ModelContext
    ) throws {
        let transaction = ExpenseTransaction(
            amount: amount,
            date: date,
            categoryId: categoryId,
            note: note?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            isRecurring: isRecurring
        )
        context.insert(transaction)
        try context.save()
    }

    static func update(
        transaction: ExpenseTransaction,
        amount: Double,
        date: Date,
        categoryId: UUID,
        note: String?,
        context: ModelContext
    ) throws {
        transaction.amount = amount
        transaction.date = date
        transaction.categoryId = categoryId
        transaction.note = note?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        try context.save()
    }

    static func delete(_ transaction: ExpenseTransaction, context: ModelContext) throws {
        context.delete(transaction)
        try context.save()
    }

    static func fetchRecent(limit: Int, context: ModelContext) throws -> [ExpenseTransaction] {
        var descriptor = FetchDescriptor<ExpenseTransaction>(
            sortBy: [SortDescriptor(\ExpenseTransaction.date, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor)
    }

    static func fetch(in interval: DateInterval, context: ModelContext) throws -> [ExpenseTransaction] {
        let start = interval.start
        let end = interval.end
        let predicate = #Predicate<ExpenseTransaction> { tx in
            tx.date >= start && tx.date < end
        }

        let descriptor = FetchDescriptor<ExpenseTransaction>(
            predicate: predicate,
            sortBy: [SortDescriptor(\ExpenseTransaction.date, order: .reverse)]
        )

        return try context.fetch(descriptor)
    }
}
