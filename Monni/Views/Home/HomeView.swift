import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.name) private var categories: [Category]

    @StateObject private var viewModel = HomeViewModel()
    @State private var editingTransaction: ExpenseTransaction?
    @State private var showAllCategories = false
    @State private var showAllRecent = false
    @State private var selectedCategoryDetails: CategoryDetailsSelection?

    private var categoryMap: [UUID: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    private var categoryBreakdown: [AnalyticsService.CategoryBreakdown] {
        AnalyticsService.categoryBreakdown(transactions: viewModel.monthlyTransactions)
    }

    private var visibleCategoryBreakdown: [AnalyticsService.CategoryBreakdown] {
        showAllCategories ? categoryBreakdown : Array(categoryBreakdown.prefix(5))
    }

    private var maxCategoryTotal: Double {
        categoryBreakdown.first?.total ?? 0
    }

    private var visibleRecentTransactions: [ExpenseTransaction] {
        showAllRecent ? viewModel.recentTransactions : Array(viewModel.recentTransactions.prefix(10))
    }

    private var recentSections: [RecentDaySection] {
        let grouped = Dictionary(grouping: visibleRecentTransactions) { tx in
            Calendar.current.startOfDay(for: tx.date)
        }

        return grouped
            .map { day, transactions in
                RecentDaySection(
                    day: day,
                    transactions: transactions.sorted { $0.date > $1.date }
                )
            }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Home")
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

                    VStack(alignment: .leading, spacing: 8) {
                        Text("This Month")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(MonniFormatters.currency.string(from: NSNumber(value: viewModel.monthTotal)) ?? "0")
                            .font(.system(size: 42, weight: .bold, design: .rounded))
                        Text(String(format: "%.1f%% vs previous month", viewModel.variation))
                            .font(.subheadline)
                            .foregroundStyle(viewModel.variation <= 0 ? .green : .orange)
                    }

                    if !categoryBreakdown.isEmpty {
                        Text("Categories")
                            .font(.headline)

                        VStack(spacing: 10) {
                            ForEach(visibleCategoryBreakdown) { item in
                                categoryBarRow(for: item)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        openCategoryDetails(for: item)
                                    }
                            }
                        }

                        if categoryBreakdown.count > 5 {
                            Button(showAllCategories ? "See less" : "See more") {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    showAllCategories.toggle()
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }

                    Text("Recent")
                        .font(.headline)

                    LazyVStack(spacing: 6) {
                        ForEach(recentSections) { section in
                            recentDayHeader(for: section)
                                .padding(.top, 4)

                            ForEach(section.transactions) { tx in
                                TransactionRowView(transaction: tx, category: categoryMap[tx.categoryId])
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        editingTransaction = tx
                                    }
                                    .swipeActions {
                                        Button(role: .destructive) {
                                            do {
                                                try TransactionService.delete(tx, context: modelContext)
                                                viewModel.reload(context: modelContext)
                                            } catch {
                                                print("Delete failed: \(error)")
                                            }
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                    }

                    if viewModel.recentTransactions.count > 10 {
                        Button(showAllRecent ? "See less" : "See more") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showAllRecent.toggle()
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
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
            .fullScreenCover(item: $editingTransaction) { tx in
                AddTransactionView(editingTransaction: tx) {
                    viewModel.reload(context: modelContext)
                }
            }
            .sheet(item: $selectedCategoryDetails) { details in
                CategoryTransactionsSheet(
                    details: details,
                    transactions: viewModel.monthlyTransactions.filter { $0.categoryId == details.categoryId },
                    categoryMap: categoryMap
                )
            }
        }
    }

    private func categoryBarRow(for item: AnalyticsService.CategoryBreakdown) -> some View {
        let barRatio = maxCategoryTotal > 0 ? (item.total / maxCategoryTotal) : 0
        let percentOfMonth = viewModel.monthTotal > 0 ? (item.total / viewModel.monthTotal) * 100 : 0
        let category = categoryMap[item.categoryId]
        let amountText = MonniFormatters.currency.string(from: NSNumber(value: item.total)) ?? "0"

        return ZStack(alignment: .leading) {
            ZStack(alignment: .leading) {
                Color.clear
                    .frame(height: 44)

                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(SecondaryColor.opacity(0.6))
                        .frame(width: max(14, proxy.size.width * barRatio), height: 44)
                }
            }
            .frame(maxWidth: .infinity)

            HStack(alignment: .center) {
                Text(category?.name ?? "Unknown")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(.black)

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 1) {
                    Text(amountText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                    Text("\(String(format: "%.1f", percentOfMonth))%")
                        .font(.caption.italic())
                        .foregroundStyle(.black.opacity(0.9))
                }
                .multilineTextAlignment(.trailing)
            }
            .padding(.horizontal, 10)
        }
    }

    private func recentDayHeader(for section: RecentDaySection) -> some View {
        let expenseTotal = section.transactions
            .filter { $0.amount > 0 }
            .reduce(0) { $0 + $1.amount }
        let earningTotal = section.transactions
            .filter { $0.amount < 0 }
            .reduce(0) { $0 + abs($1.amount) }

        return HStack(alignment: .center, spacing: 8) {
            Text(MonniFormatters.shortDate.string(from: section.day))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)

            Spacer()

            if expenseTotal > 0 {
                Text("-\(MonniFormatters.currency.string(from: NSNumber(value: expenseTotal)) ?? "0")")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.red)
            }

            if earningTotal > 0 {
                Text("+\(MonniFormatters.currency.string(from: NSNumber(value: earningTotal)) ?? "0")")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            }
        }
    }

    private func openCategoryDetails(for item: AnalyticsService.CategoryBreakdown) {
        let category = categoryMap[item.categoryId]
        selectedCategoryDetails = CategoryDetailsSelection(
            categoryId: item.categoryId,
            categoryName: category?.name ?? "Unknown",
            categoryIcon: category?.icon ?? "questionmark",
            categoryColor: category?.color ?? "#999999"
        )
    }
}

private struct RecentDaySection: Identifiable {
    let day: Date
    let transactions: [ExpenseTransaction]

    var id: Date { day }
}

private struct CategoryDetailsSelection: Identifiable {
    let categoryId: UUID
    let categoryName: String
    let categoryIcon: String
    let categoryColor: String

    var id: UUID { categoryId }
}

private struct CategoryTransactionsSheet: View {
    let details: CategoryDetailsSelection
    let transactions: [ExpenseTransaction]
    let categoryMap: [UUID: Category]

    @State private var editingTransaction: ExpenseTransaction?

    private var sections: [RecentDaySection] {
        let grouped = Dictionary(grouping: transactions) { tx in
            Calendar.current.startOfDay(for: tx.date)
        }

        return grouped
            .map { day, transactions in
                RecentDaySection(
                    day: day,
                    transactions: transactions.sorted { $0.date > $1.date }
                )
            }
            .sorted { $0.day > $1.day }
    }

    private var monthTotal: Double {
        transactions.reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        CategoryIconView(
                            icon: details.categoryIcon,
                            color: Color(hex: details.categoryColor),
                            size: 15
                        )
                        Text(details.categoryName)
                            .font(.headline)
                        Spacer()
                        Text(MonniFormatters.currency.string(from: NSNumber(value: monthTotal)) ?? "0")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.bottom, 2)

                    if sections.isEmpty {
                        Text("No transactions for this category this month.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        LazyVStack(spacing: 6) {
                            ForEach(sections) { section in
                                Text(MonniFormatters.shortDate.string(from: section.day))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 4)

                                ForEach(section.transactions) { tx in
                                    TransactionRowView(transaction: tx, category: categoryMap[tx.categoryId])
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            editingTransaction = tx
                                        }
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Category details")
            .navigationBarTitleDisplayMode(.inline)
        }
        .fullScreenCover(item: $editingTransaction) { tx in
            AddTransactionView(editingTransaction: tx) { }
        }
        .presentationDetents([.medium, .large])
    }
}
