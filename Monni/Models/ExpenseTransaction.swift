import Foundation
import SwiftData

@Model
final class ExpenseTransaction {
    @Attribute(.unique) var id: UUID
    var amount: Double
    var date: Date
    var categoryId: UUID
    var note: String?
    var isRecurring: Bool?

    init(
        id: UUID = UUID(),
        amount: Double,
        date: Date,
        categoryId: UUID,
        note: String? = nil,
        isRecurring: Bool? = nil
    ) {
        self.id = id
        self.amount = amount
        self.date = date
        self.categoryId = categoryId
        self.note = note
        self.isRecurring = isRecurring
    }
}
