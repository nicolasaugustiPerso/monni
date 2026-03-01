import Foundation

enum AnalyticsService {
    struct CategoryBreakdown: Identifiable {
        let id = UUID()
        let categoryId: UUID
        let total: Double
    }

    struct WeekdaySpend: Identifiable {
        let id = UUID()
        let weekdayIndex: Int
        let total: Double

        var shortLabel: String {
            let symbols = Calendar.current.shortWeekdaySymbols
            let normalized = max(1, min(7, weekdayIndex)) - 1
            return symbols[normalized]
        }
    }

    struct MonthlyTrend: Identifiable {
        let id = UUID()
        let month: Date
        let total: Double
    }

    static func monthlyTotal(transactions: [ExpenseTransaction]) -> Double {
        transactions.reduce(0) { $0 + $1.amount }
    }

    static func dailyAverage(transactions: [ExpenseTransaction], in interval: DateInterval) -> Double {
        let total = monthlyTotal(transactions: transactions)
        let days = max(1, Calendar.current.dateComponents([.day], from: interval.start, to: interval.end).day ?? 1)
        return total / Double(days)
    }

    static func monthOverMonthVariation(current: Double, previous: Double) -> Double {
        guard previous > 0 else { return current == 0 ? 0 : 100 }
        return ((current - previous) / previous) * 100
    }

    static func categoryBreakdown(transactions: [ExpenseTransaction]) -> [CategoryBreakdown] {
        let grouped = Dictionary(grouping: transactions, by: { $0.categoryId })
        return grouped.map { key, value in
            CategoryBreakdown(categoryId: key, total: value.reduce(0) { $0 + $1.amount })
        }
        .sorted { $0.total > $1.total }
    }

    static func spendByWeekday(transactions: [ExpenseTransaction]) -> [WeekdaySpend] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: transactions) { tx in
            calendar.component(.weekday, from: tx.date)
        }

        return (1...7).map { weekday in
            let total = grouped[weekday, default: []].reduce(0) { $0 + $1.amount }
            return WeekdaySpend(weekdayIndex: weekday, total: total)
        }
    }

    static func monthlyTrend(transactions: [ExpenseTransaction], monthsBack: Int) -> [MonthlyTrend] {
        let calendar = Calendar.current
        let now = Date()

        let buckets: [Date] = (0..<monthsBack).compactMap { offset in
            calendar.date(byAdding: .month, value: -offset, to: now)?.startOfMonth
        }.sorted()

        return buckets.map { monthStart in
            let monthInterval = calendar.dateInterval(of: .month, for: monthStart)!
            let total = transactions
                .filter { monthInterval.contains($0.date) }
                .reduce(0) { $0 + $1.amount }
            return MonthlyTrend(month: monthStart, total: total)
        }
    }
}
