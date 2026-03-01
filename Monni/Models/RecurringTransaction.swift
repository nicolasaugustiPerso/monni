import Foundation
import SwiftData

enum RecurrenceFrequency: String, Codable, CaseIterable, Identifiable {
    case monthly
    case weekly

    var id: String { rawValue }
}

@Model
final class RecurringTransaction {
    @Attribute(.unique) var id: UUID
    var amount: Double
    var categoryId: UUID
    var frequencyRawValue: String
    var startDate: Date

    var frequency: RecurrenceFrequency {
        get { RecurrenceFrequency(rawValue: frequencyRawValue) ?? .monthly }
        set { frequencyRawValue = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        amount: Double,
        categoryId: UUID,
        frequency: RecurrenceFrequency,
        startDate: Date
    ) {
        self.id = id
        self.amount = amount
        self.categoryId = categoryId
        self.frequencyRawValue = frequency.rawValue
        self.startDate = startDate
    }
}
