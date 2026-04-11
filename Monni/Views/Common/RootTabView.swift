import SwiftUI
import SwiftData
import UIKit

struct RootTabView: View {
    enum MainTab: Int {
        case home = 0
        case insights = 1
        case centerSpacer = 2
        case later = 3
        case settings = 4
    }

    @Environment(\.modelContext) private var modelContext
    @Query private var recurringItems: [RecurringTransaction]
    @Query private var allTransactions: [ExpenseTransaction]

    @State private var selectedTab: MainTab = .home
    @State private var lastRealTab: MainTab = .home
    @State private var addSheetPresented = false
    private let tabBarLift: CGFloat = 10

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                HomeView()
                    .tabItem {
                        Label("Home", systemImage: "house.fill")
                    }
                    .tag(MainTab.home)

                InsightsView()
                    .tabItem {
                        Label("Insights", systemImage: "chart.xyaxis.line")
                    }
                    .tag(MainTab.insights)

                Color.clear
                    .tabItem {
                        Text("")
                    }
                    .tag(MainTab.centerSpacer)

                BudgetView()
                    .tabItem {
                        Label("Budget", systemImage: "bag.fill")
                    }
                    .tag(MainTab.later)

                SettingsView()
                    .tabItem {
                        Label("Settings", systemImage: "gearshape.fill")
                    }
                    .tag(MainTab.settings)
            }
            .tint(PrimaryColor)
            .padding(.bottom, tabBarLift)

            Button {
                addSheetPresented = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(
                        Circle()
                            .fill(PrimaryColor)
                    )
            }
            .padding(.bottom, 35)
            .accessibilityLabel("Add")
        }
        .onChange(of: selectedTab) { _, newValue in
            if newValue == .centerSpacer {
                selectedTab = lastRealTab
            } else {
                lastRealTab = newValue
            }
        }
        .fullScreenCover(isPresented: $addSheetPresented) {
            AddTransactionView(editingTransaction: nil) {}
        }
        .onAppear {
            configureTabBarItemsAlignment()
            do {
                try SeedService.ensureDefaultCategories(context: modelContext)
            } catch {
                print("RootTabView seed error: \(error)")
            }
            do {
                try RecurringService.migrateRecurringFlags(
                    recurringItems: recurringItems,
                    existingTransactions: allTransactions,
                    referenceDate: Date(),
                    context: modelContext
                )
            } catch {
                print("RootTabView migrate error: \(error)")
            }
            do {
                try RecurringService.generatePendingTransactions(
                    recurringItems: recurringItems,
                    existingTransactions: allTransactions,
                    referenceDate: Date(),
                    context: modelContext
                )
            } catch {
                print("RootTabView generate error: \(error)")
            }
        }
    }

    private func configureTabBarItemsAlignment() {
        UITabBarItem.appearance().imageInsets = UIEdgeInsets(top: -3, left: 0, bottom: 3, right: 0)
        UITabBarItem.appearance().titlePositionAdjustment = UIOffset(horizontal: 0, vertical: -2)
    }
}

struct BudgetView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.name) private var categories: [Category]
    @Query private var recurringItems: [RecurringTransaction]

    @AppStorage("categoryBudgetsGlobalJSON") private var categoryBudgetsGlobalJSON = "{}"
    @AppStorage("categoryBudgetsMonthlyJSON") private var categoryBudgetsMonthlyJSON = "{}"

    @StateObject private var viewModel = BudgetViewModel()

    private var budgetMapGlobal: [String: Double] { decodeBudgetMap(categoryBudgetsGlobalJSON) }
    private var budgetMapMonthly: [String: Double] { decodeBudgetMap(categoryBudgetsMonthlyJSON) }

    private var monthKey: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: viewModel.monthDate)
    }

    private var totalBudget: Double {
        categories.reduce(0) { $0 + budgetFor(categoryId: $1.id) }
    }

    private var totalActual: Double {
        viewModel.monthlyTransactions
            .filter { $0.amount > 0 }
            .reduce(0) { $0 + $1.amount }
    }

    private var totalRemaining: Double {
        totalBudget - totalActual
    }

    private var totalRecurring: Double {
        recurringTotal(in: viewModel.currentMonthInterval)
    }

    private var remainingAfterRecurring: Double {
        totalRemaining - totalRecurring
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Budget")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.black)

                    MonthSwitcherView(
                        month: viewModel.monthDate,
                        previousAction: {
                            viewModel.goToPreviousMonth()
                            viewModel.reload(context: modelContext)
                        },
                        nextAction: {
                            viewModel.goToNextMonth()
                            viewModel.reload(context: modelContext)
                        }
                    )

                    HStack(spacing: 8) {
                        metricCard(title: "Total Budget", value: currencyText(totalBudget))
                        metricCard(title: "Total Actual", value: currencyText(totalActual))
                        metricCard(title: "Remaining", value: currencyText(totalRemaining))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recurring this month: \(currencyText(totalRecurring))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Remaining after recurring: \(currencyText(remainingAfterRecurring))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    NavigationLink {
                        CategoryBudgetsView()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "slider.horizontal.3")
                            Text("Edit category budgets")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                        .background(Color.secondary.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    budgetTable
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    MonniTopLogoView()
                }
            }
            .onAppear { viewModel.reload(context: modelContext) }
            .onReceive(NotificationCenter.default.publisher(for: .transactionsDidChange)) { _ in
                viewModel.reload(context: modelContext)
            }
        }
    }

    private var budgetTable: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text("Category")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Budget")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Text("Actual")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Text("Remaining")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 8)

            VStack(spacing: 8) {
                ForEach(categories) { category in
                    let budget = budgetFor(categoryId: category.id)
                    let actual = actualFor(categoryId: category.id)
                    let remaining = budget - actual
                    let isOver = actual > budget
                    let rowColor = isOver
                        ? Color.red.opacity(0.12)
                        : Color.green.opacity(0.12)

                    HStack(spacing: 12) {
                        HStack(spacing: 8) {
                            CategoryIconView(
                                icon: category.icon,
                                color: Color(hex: category.color),
                                size: 14
                            )
                            Text(category.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Text(currencyText(budget))
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .trailing)

                        Text(currencyText(actual))
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .trailing)

                        Text(currencyText(remaining))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isOver ? Color.red.opacity(0.9) : Color.green)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                    .background(rowColor)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func budgetFor(categoryId: UUID) -> Double {
        let monthlyKey = "\(monthKey)|\(categoryId.uuidString)"
        if let monthly = budgetMapMonthly[monthlyKey] { return monthly }
        return budgetMapGlobal[categoryId.uuidString] ?? 0
    }

    private func actualFor(categoryId: UUID) -> Double {
        viewModel.monthlyTransactions
            .filter { $0.categoryId == categoryId && $0.amount > 0 }
            .reduce(0) { $0 + $1.amount }
    }

    private func recurringTotal(in interval: DateInterval) -> Double {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: interval.start)
        let endExclusive = interval.end
        var total = 0.0

        while day < endExclusive {
            for recurring in recurringItems {
                if recurringOccurs(recurring, on: day) {
                    total += recurring.amount
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        return total
    }

    private func recurringOccurs(_ recurring: RecurringTransaction, on day: Date) -> Bool {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: recurring.startDate)
        let target = calendar.startOfDay(for: day)
        guard target >= start else { return false }

        if recurring.frequency == .weekly {
            let dayDiff = calendar.dateComponents([.day], from: start, to: target).day ?? 0
            return dayDiff % 7 == 0
        }

        var cursor = start
        var steps = 0
        while cursor < target && steps < 240 {
            guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
            cursor = next
            steps += 1
        }
        return cursor == target
    }

    private func currencyText(_ value: Double) -> String {
        MonniFormatters.currency.string(from: NSNumber(value: value)) ?? "0"
    }

    private func metricCard(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 58)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func decodeBudgetMap(_ json: String) -> [String: Double] {
        guard let data = json.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: Double].self, from: data) else {
            return [:]
        }
        return map
    }
}

@MainActor
final class BudgetViewModel: ObservableObject {
    @Published var monthDate: Date = Date().startOfMonth
    @Published var monthlyTransactions: [ExpenseTransaction] = []

    var currentMonthInterval: DateInterval {
        DateInterval(start: monthDate.startOfMonth, end: monthDate.endOfMonth)
    }

    func reload(context: ModelContext) {
        do {
            monthlyTransactions = try TransactionService.fetch(in: currentMonthInterval, context: context)
        } catch {
            print("BudgetViewModel reload error: \(error)")
        }
    }

    func goToPreviousMonth() {
        monthDate = Calendar.current.date(byAdding: .month, value: -1, to: monthDate) ?? monthDate
    }

    func goToNextMonth() {
        monthDate = Calendar.current.date(byAdding: .month, value: 1, to: monthDate) ?? monthDate
    }
}
