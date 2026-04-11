import Foundation
import SwiftData

@MainActor
final class InsightsViewModel: ObservableObject {
    enum Scope: String, CaseIterable, Identifiable {
        case monthly
        case weekly
        case annual
        case comparison

        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    @Published var selectedScope: Scope = .monthly
    @Published var allTransactions: [ExpenseTransaction] = []
    @Published var monthDate: Date = Date().startOfMonth

    func reload(context: ModelContext) {
        do {
            allTransactions = try context.fetch(
                FetchDescriptor<ExpenseTransaction>(
                    sortBy: [SortDescriptor(\ExpenseTransaction.date, order: .forward)]
                )
            )
        } catch {
            print("InsightsViewModel reload error: \(error)")
        }
    }

    var currentMonthInterval: DateInterval {
        DateInterval(start: monthDate.startOfMonth, end: monthDate.endOfMonth)
    }

    var monthlyTransactions: [ExpenseTransaction] {
        allTransactions.filter { currentMonthInterval.contains($0.date) }
    }

    var currentYearInterval: DateInterval {
        let calendar = Calendar.current
        let now = Date()
        let start = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now
        let end = calendar.date(byAdding: .year, value: 1, to: start) ?? now
        return DateInterval(start: start, end: end)
    }

    var annualTransactions: [ExpenseTransaction] {
        allTransactions.filter { currentYearInterval.contains($0.date) }
    }
}
