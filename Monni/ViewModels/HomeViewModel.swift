import Foundation
import SwiftData

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var monthDate: Date = Date().startOfMonth
    @Published var monthlyTransactions: [ExpenseTransaction] = []
    @Published var previousMonthlyTransactions: [ExpenseTransaction] = []
    @Published var recentTransactions: [ExpenseTransaction] = []

    func reload(context: ModelContext) {
        do {
            let currentInterval = DateInterval(start: monthDate.startOfMonth, end: monthDate.endOfMonth)
            let previousStart = Calendar.current.date(byAdding: .month, value: -1, to: monthDate.startOfMonth) ?? monthDate
            let previousInterval = DateInterval(start: previousStart.startOfMonth, end: previousStart.endOfMonth)

            monthlyTransactions = try TransactionService.fetch(in: currentInterval, context: context)
            previousMonthlyTransactions = try TransactionService.fetch(in: previousInterval, context: context)
            recentTransactions = Array(monthlyTransactions.prefix(10))
        } catch {
            print("HomeViewModel reload error: \(error)")
        }
    }

    var monthTotal: Double {
        AnalyticsService.monthlyTotal(transactions: monthlyTransactions)
    }

    var previousMonthTotal: Double {
        AnalyticsService.monthlyTotal(transactions: previousMonthlyTransactions)
    }

    var variation: Double {
        AnalyticsService.monthOverMonthVariation(current: monthTotal, previous: previousMonthTotal)
    }

    func goToPreviousMonth() {
        monthDate = Calendar.current.date(byAdding: .month, value: -1, to: monthDate) ?? monthDate
    }

    func goToNextMonth() {
        monthDate = Calendar.current.date(byAdding: .month, value: 1, to: monthDate) ?? monthDate
    }
}
