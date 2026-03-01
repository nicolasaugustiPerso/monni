import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    enum MonthlyChartMode: String, CaseIterable, Identifiable {
        case all = "All"
        case splitByCategory = "Split by category"

        var id: String { rawValue }
    }

    enum AnnualChartMode: String, CaseIterable, Identifiable {
        case annual = "Annual"
        case splitByMonth = "Split by month"

        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.name) private var categories: [Category]
    @StateObject private var viewModel = InsightsViewModel()
    @State private var selectedMonthlyPoint: DailyCumulativePoint?
    @State private var selectedAnnualPoint: DailyCumulativePoint?
    @State private var selectedCategoryIds: Set<UUID> = []
    @State private var filterSheetPresented = false
    @State private var hasEditedFilter = false
    @State private var monthlyChartMode: MonthlyChartMode = .all
    @State private var annualChartMode: AnnualChartMode = .annual
    @AppStorage("insightsMonthlyHoverTopCount") private var monthlyHoverTopCount = 4

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Scope", selection: $viewModel.selectedScope) {
                        ForEach(InsightsViewModel.Scope.allCases) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text(filterSummaryText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            filterSheetPresented = true
                        } label: {
                            Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
                                .font(.subheadline.weight(.semibold))
                        }
                    }

                    switch viewModel.selectedScope {
                    case .monthly:
                        monthlyContent
                    case .annual:
                        annualContent
                    }
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MonniPageTitleView(title: "Insights", icon: "chart.xyaxis.line")
                }
                ToolbarItem(placement: .principal) {
                    MonniTopLogoView()
                }
            }
            .onAppear {
                viewModel.reload(context: modelContext)
                initializeSelectionIfNeeded()
            }
            .onChange(of: categories.count) { _, _ in
                initializeSelectionIfNeeded()
            }
            .sheet(isPresented: $filterSheetPresented) {
                CategoryFilterSheet(
                    categories: categories,
                    selectedCategoryIds: $selectedCategoryIds,
                    hasEditedFilter: $hasEditedFilter
                )
            }
        }
    }

    private var monthlyContent: some View {
        let monthly = filteredTransactions(from: viewModel.monthlyTransactions)
        let total = AnalyticsService.monthlyTotal(transactions: monthly)
        let dailyAverage = AnalyticsService.dailyAverage(transactions: monthly, in: viewModel.currentMonthInterval)
        let transactionCount = monthly.count
        let avgPerTransaction = transactionCount > 0 ? total / Double(transactionCount) : 0
        let cumulativePoints = cumulativePoints(for: monthly, interval: viewModel.currentMonthInterval)
        let splitPoints = splitByCategoryPoints(for: monthly, interval: viewModel.currentMonthInterval)
        let legendItems = splitCategoryLegendItems(from: splitPoints)
        let legendDisplayItems = legendItems.map {
            LegendDisplayItem(id: $0.id.uuidString, label: $0.label, color: $0.color)
        }
        let lastPoint = cumulativePoints.last
        let monthlyChartView: AnyView = {
            if monthlyChartMode == .all {
                return AnyView(
                    monthlyCumulativeChart(
                        points: cumulativePoints,
                        selectedPoint: $selectedMonthlyPoint,
                        lastPoint: lastPoint,
                        monthlyTransactions: monthly,
                        interval: viewModel.currentMonthInterval
                    )
                )
            }

            return AnyView(
                VStack(alignment: .leading, spacing: 10) {
                    splitLegend(items: legendDisplayItems)
                    monthlySplitChart(points: splitPoints, interval: viewModel.currentMonthInterval)
                }
            )
        }()

        return VStack(alignment: .leading, spacing: 16) {
            MonthSwitcherView(
                month: viewModel.monthDate,
                previousAction: {
                    viewModel.monthDate = Calendar.current.date(byAdding: .month, value: -1, to: viewModel.monthDate) ?? viewModel.monthDate
                    selectedMonthlyPoint = nil
                },
                nextAction: {
                    viewModel.monthDate = Calendar.current.date(byAdding: .month, value: 1, to: viewModel.monthDate) ?? viewModel.monthDate
                    selectedMonthlyPoint = nil
                }
            )

            Text("Monthly Overview")
                .font(.headline)

            HStack(spacing: 8) {
                metricCard(title: "Total", value: currencyText(total))
                metricCard(title: "Daily Avg", value: currencyText(dailyAverage))
                metricCard(title: "# Trx", value: "\(transactionCount)")
                metricCard(title: "Avg / Tx", value: currencyText(avgPerTransaction))
            }

            Picker("Monthly chart mode", selection: $monthlyChartMode) {
                ForEach(MonthlyChartMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            monthlyChartView
        }
    }

    private var annualContent: some View {
        let annual = filteredTransactions(from: viewModel.annualTransactions)
        let total = AnalyticsService.monthlyTotal(transactions: annual)
        let dailyAverage = AnalyticsService.dailyAverage(transactions: annual, in: ytdInterval)
        let transactionCount = annual.count
        let avgPerTransaction = transactionCount > 0 ? total / Double(transactionCount) : 0
        let ytdPoints = cumulativePoints(for: annual, interval: ytdInterval)
        let splitPoints = splitByMonthPoints(for: annual, year: currentYear)
        let legendItems = splitLegendItems(from: splitPoints)
        let legendDisplayItems = legendItems.map {
            LegendDisplayItem(id: "\($0.month)", label: $0.monthLabel, color: $0.color)
        }
        let splitDomain = legendItems.map { $0.monthLabel }
        let splitRange = legendItems.map { $0.color }
        let annualChartView: AnyView = {
            if annualChartMode == .annual {
                return AnyView(
                    cumulativeChart(
                        points: ytdPoints,
                        selectedPoint: $selectedAnnualPoint,
                        lastPoint: ytdPoints.last
                    )
                )
            }

            return AnyView(
                VStack(alignment: .leading, spacing: 10) {
                    splitLegend(items: legendDisplayItems)
                    annualSplitChart(points: splitPoints, domain: splitDomain, range: splitRange)
                }
            )
        }()

        return VStack(alignment: .leading, spacing: 16) {
            Text("Annual Overview (YTD)")
                .font(.headline)

            HStack(spacing: 8) {
                metricCard(title: "Total", value: currencyText(total))
                metricCard(title: "Daily Avg", value: currencyText(dailyAverage))
                metricCard(title: "# Trx", value: "\(transactionCount)")
                metricCard(title: "Avg / Tx", value: currencyText(avgPerTransaction))
            }

            Picker("Annual chart mode", selection: $annualChartMode) {
                ForEach(AnnualChartMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            annualChartView
        }
    }

    private func monthlySplitChart(
        points: [SplitByCategoryPoint],
        interval: DateInterval
    ) -> some View {
        let domain = monthXDomain(for: interval)
        let yUpper = normalizedYUpperBound(maxValue: points.map(\.total).max() ?? 0)

        return Chart(points) { item in
            LineMark(
                x: .value("Day", item.date),
                y: .value("Cumulative", item.total),
                series: .value("Category", item.categoryLabel)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(item.color)
        }
        .frame(height: 240)
        .chartXScale(domain: domain)
        .chartYScale(domain: 0...yUpper)
    }

    private func annualSplitChart(
        points: [SplitByMonthPoint],
        domain: [String],
        range: [Color]
    ) -> some View {
        Chart(points) { item in
            LineMark(
                x: .value("Day", item.day),
                y: .value("Cumulative", item.total)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(by: .value("Month", item.monthLabel))
        }
        .frame(height: 240)
        .chartXAxis {
            AxisMarks(values: [1, 7, 14, 21, 28, 31])
        }
        .chartForegroundStyleScale(domain: domain, range: range)
    }

    private func cumulativeChart(
        points: [DailyCumulativePoint],
        selectedPoint: Binding<DailyCumulativePoint?>,
        lastPoint: DailyCumulativePoint?
    ) -> some View {
        Chart(points) { item in
            LineMark(
                x: .value("Day", item.date),
                y: .value("Cumulative", item.total)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(.blue.gradient)

            if item.id == lastPoint?.id {
                PointMark(
                    x: .value("Day", item.date),
                    y: .value("Cumulative", item.total)
                )
                .foregroundStyle(.blue)
                .annotation(position: .topTrailing) {
                    Text(currencyText(item.total))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.12))
                        .clipShape(Capsule())
                }
            }

            if let selected = selectedPoint.wrappedValue {
                RuleMark(x: .value("Selected day", selected.date))
                    .foregroundStyle(.secondary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

                PointMark(
                    x: .value("Selected day", selected.date),
                    y: .value("Selected value", selected.total)
                )
                .foregroundStyle(.blue)
                .annotation(position: .top) {
                    Text(currencyText(selected.total))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(.systemBackground))
                        .clipShape(Capsule())
                }
            }
        }
        .frame(height: 220)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let origin = geometry[proxy.plotAreaFrame].origin
                                let x = value.location.x - origin.x
                                guard x >= 0, x <= proxy.plotAreaSize.width,
                                      let date: Date = proxy.value(atX: x) else {
                                    return
                                }
                                selectedPoint.wrappedValue = nearestPoint(to: date, in: points)
                            }
                            .onEnded { _ in
                                selectedPoint.wrappedValue = nil
                            }
                    )
            }
        }
    }

    private func monthlyCumulativeChart(
        points: [DailyCumulativePoint],
        selectedPoint: Binding<DailyCumulativePoint?>,
        lastPoint: DailyCumulativePoint?,
        monthlyTransactions: [ExpenseTransaction],
        interval: DateInterval
    ) -> some View {
        let domain = monthXDomain(for: interval)
        let yUpper = normalizedYUpperBound(maxValue: points.map(\.total).max() ?? 0)

        return Chart(points) { item in
            LineMark(
                x: .value("Day", item.date),
                y: .value("Cumulative", item.total)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(.blue.gradient)

            if item.id == lastPoint?.id {
                PointMark(
                    x: .value("Day", item.date),
                    y: .value("Cumulative", item.total)
                )
                .foregroundStyle(.blue)
                .annotation(position: .topTrailing) {
                    Text(currencyText(item.total))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.12))
                        .clipShape(Capsule())
                }
            }

            if let selected = selectedPoint.wrappedValue {
                let breakdown = monthlyCategoryBreakdownLines(
                    at: selected.date,
                    transactions: monthlyTransactions,
                    interval: interval,
                    topCount: monthlyHoverTopCount
                )

                RuleMark(x: .value("Selected day", selected.date))
                    .foregroundStyle(.secondary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

                PointMark(
                    x: .value("Selected day", selected.date),
                    y: .value("Selected value", selected.total)
                )
                .foregroundStyle(.blue)
                .annotation(position: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(currencyText(selected.total))
                            .font(.caption.weight(.semibold))

                        ForEach(breakdown) { line in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(line.color)
                                    .frame(width: 6, height: 6)
                                Text(line.label)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 8)
                                Text(currencyText(line.amount))
                                    .font(.caption2.weight(.semibold))
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .frame(height: 220)
        .chartXScale(domain: domain)
        .chartYScale(domain: 0...yUpper)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let origin = geometry[proxy.plotAreaFrame].origin
                                let x = value.location.x - origin.x
                                guard x >= 0, x <= proxy.plotAreaSize.width,
                                      let date: Date = proxy.value(atX: x) else {
                                    return
                                }
                                selectedPoint.wrappedValue = nearestPoint(to: date, in: points)
                            }
                            .onEnded { _ in
                                selectedPoint.wrappedValue = nil
                            }
                    )
            }
        }
    }

    private func splitLegend(items: [LegendDisplayItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(items) { item in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 8, height: 8)
                        Text(item.label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func metricCard(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 58)
        .padding(.horizontal, 6)
        .multilineTextAlignment(.center)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func currencyText(_ value: Double) -> String {
        MonniFormatters.currency.string(from: NSNumber(value: value)) ?? "0"
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    private var ytdInterval: DateInterval {
        let calendar = Calendar.current
        let now = Date()
        let start = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return DateInterval(start: start, end: end)
    }

    private func cumulativePoints(
        for transactions: [ExpenseTransaction],
        interval: DateInterval
    ) -> [DailyCumulativePoint] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: transactions) { tx in
            calendar.startOfDay(for: tx.date)
        }
        .mapValues { dayTransactions in
            dayTransactions.reduce(0) { $0 + $1.amount }
        }

        let start = calendar.startOfDay(for: interval.start)
        let today = calendar.startOfDay(for: Date())
        guard let intervalLastDay = calendar.date(byAdding: .day, value: -1, to: interval.end) else { return [] }
        let end = min(today, calendar.startOfDay(for: intervalLastDay))
        guard start <= end else { return [] }

        var points: [DailyCumulativePoint] = []
        var runningTotal = 0.0
        var current = start

        while current <= end {
            runningTotal += grouped[current] ?? 0
            points.append(DailyCumulativePoint(date: current, total: runningTotal))
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
        }

        return points
    }

    private func splitByMonthPoints(
        for transactions: [ExpenseTransaction],
        year: Int
    ) -> [SplitByMonthPoint] {
        let calendar = Calendar.current
        let currentMonth = calendar.component(.month, from: Date())
        let monthSymbols = MonniFormatters.monthYear.monthSymbols ?? calendar.shortMonthSymbols

        let byMonth = Dictionary(grouping: transactions) { tx in
            calendar.component(.month, from: tx.date)
        }

        var points: [SplitByMonthPoint] = []

        for month in 1...currentMonth {
            let monthlyTransactions = byMonth[month, default: []]
            let dailyTotals = Dictionary(grouping: monthlyTransactions) { tx in
                calendar.component(.day, from: tx.date)
            }
            .mapValues { $0.reduce(0) { $0 + $1.amount } }

            var running = 0.0
            let label = monthSymbols[max(0, min(monthSymbols.count - 1, month - 1))]
            let daysInMonth = calendar.range(of: .day, in: .month, for: monthDate(year: year, month: month))?.count ?? 31

            for day in 1...31 {
                if day <= daysInMonth {
                    running += dailyTotals[day] ?? 0
                }
                points.append(
                    SplitByMonthPoint(
                        month: month,
                        monthLabel: label,
                        day: day,
                        total: running
                    )
                )
            }
        }

        return points
    }

    private func splitByCategoryPoints(
        for transactions: [ExpenseTransaction],
        interval: DateInterval
    ) -> [SplitByCategoryPoint] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: interval.start)
        let today = calendar.startOfDay(for: Date())
        guard let intervalLastDay = calendar.date(byAdding: .day, value: -1, to: interval.end) else { return [] }
        let end = min(today, calendar.startOfDay(for: intervalLastDay))
        guard start <= end else { return [] }

        let groupedByCategory = Dictionary(grouping: transactions, by: \.categoryId)
        var points: [SplitByCategoryPoint] = []

        for category in categories where selectedCategoryIds.contains(category.id) {
            let byDay = Dictionary(grouping: groupedByCategory[category.id, default: []]) { tx in
                calendar.startOfDay(for: tx.date)
            }
            .mapValues { $0.reduce(0) { $0 + $1.amount } }

            var runningTotal = 0.0
            var current = start

            while current <= end {
                runningTotal += byDay[current] ?? 0
                points.append(
                    SplitByCategoryPoint(
                        categoryId: category.id,
                        categoryLabel: category.name,
                        date: current,
                        total: runningTotal,
                        color: Color(hex: category.color)
                    )
                )
                guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
                current = next
            }
        }

        return points
    }

    private func splitCategoryLegendItems(from points: [SplitByCategoryPoint]) -> [CategoryLegendItem] {
        var items: [CategoryLegendItem] = []
        var seen = Set<UUID>()

        for point in points {
            guard !seen.contains(point.categoryId) else { continue }
            guard let category = categories.first(where: { $0.id == point.categoryId }) else { continue }

            items.append(
                CategoryLegendItem(
                    id: point.categoryId,
                    label: point.categoryLabel,
                    color: Color(hex: category.color)
                )
            )
            seen.insert(point.categoryId)
        }

        items.sort { $0.label < $1.label }
        return items
    }

    private func monthlyCategoryBreakdownLines(
        at date: Date,
        transactions: [ExpenseTransaction],
        interval: DateInterval,
        topCount: Int
    ) -> [CategoryBreakdownLine] {
        let clampedTop = max(1, min(topCount, 12))
        let start = interval.start
        let end = date
        let filtered = transactions.filter { $0.date >= start && $0.date <= end }

        var totalsByCategory: [UUID: Double] = [:]
        for tx in filtered {
            totalsByCategory[tx.categoryId, default: 0] += tx.amount
        }

        let sorted: [CategoryBreakdownLine] = totalsByCategory.compactMap { categoryId, amount in
            guard let category = categories.first(where: { $0.id == categoryId }) else { return nil }
            return CategoryBreakdownLine(
                label: category.name,
                amount: amount,
                color: Color(hex: category.color)
            )
        }
        .sorted { $0.amount > $1.amount }

        if sorted.count <= clampedTop {
            return sorted
        }

        let top = Array(sorted.prefix(clampedTop))
        let otherAmount = sorted.dropFirst(clampedTop).reduce(0) { $0 + $1.amount }
        return top + [CategoryBreakdownLine(label: "Other", amount: otherAmount, color: .secondary)]
    }

    private func monthXDomain(for interval: DateInterval) -> ClosedRange<Date> {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: interval.start)
        let endExclusive = interval.end
        let end = calendar.date(byAdding: .second, value: -1, to: endExclusive) ?? endExclusive
        return start...end
    }

    private func normalizedYUpperBound(maxValue: Double) -> Double {
        let padded = maxValue * 1.1
        return max(100, padded)
    }

    private func splitLegendItems(from points: [SplitByMonthPoint]) -> [SplitLegendItem] {
        let monthsByIndex = Dictionary(grouping: points, by: \.month)
            .compactMap { month, entries in
                entries.first.map { (month: month, label: $0.monthLabel) }
            }
            .sorted { $0.month < $1.month }
        let palette: [Color] = [.blue, .mint, .orange, .pink, .purple, .teal, .indigo, .green, .red, .cyan, .brown, .gray]

        return monthsByIndex.enumerated().map { index, value in
            SplitLegendItem(month: value.month, monthLabel: value.label, color: palette[index % palette.count])
        }
    }

    private func monthDate(year: Int, month: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
    }

    private func nearestPoint(to date: Date, in points: [DailyCumulativePoint]) -> DailyCumulativePoint? {
        points.min { lhs, rhs in
            abs(lhs.date.timeIntervalSince(date)) < abs(rhs.date.timeIntervalSince(date))
        }
    }

    private func filteredTransactions(from transactions: [ExpenseTransaction]) -> [ExpenseTransaction] {
        transactions.filter { selectedCategoryIds.contains($0.categoryId) }
    }

    private var filterSummaryText: String {
        if selectedCategoryIds.isEmpty { return "No category selected" }
        if selectedCategoryIds.count == categories.count { return "All categories" }
        return "\(selectedCategoryIds.count) selected"
    }

    private func initializeSelectionIfNeeded() {
        guard !hasEditedFilter, selectedCategoryIds.isEmpty, !categories.isEmpty else { return }
        selectedCategoryIds = Set(categories.map(\.id))
    }
}

private struct DailyCumulativePoint: Identifiable {
    let date: Date
    let total: Double

    var id: Date { date }
}

private struct SplitByMonthPoint: Identifiable {
    let month: Int
    let monthLabel: String
    let day: Int
    let total: Double

    var id: String { "\(month)-\(day)" }
}

private struct SplitByCategoryPoint: Identifiable {
    let categoryId: UUID
    let categoryLabel: String
    let date: Date
    let total: Double
    let color: Color

    var id: String { "\(categoryId.uuidString)-\(date.timeIntervalSince1970)" }
}

private struct CategoryLegendItem: Identifiable {
    let id: UUID
    let label: String
    let color: Color
}

private struct CategoryBreakdownLine: Identifiable {
    let id = UUID()
    let label: String
    let amount: Double
    let color: Color
}

private struct LegendDisplayItem: Identifiable {
    let id: String
    let label: String
    let color: Color
}

private struct SplitLegendItem: Identifiable {
    let month: Int
    let monthLabel: String
    let color: Color

    var id: Int { month }
}

private struct CategoryFilterSheet: View {
    @Environment(\.dismiss) private var dismiss

    let categories: [Category]
    @Binding var selectedCategoryIds: Set<UUID>
    @Binding var hasEditedFilter: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    Button("Select all") {
                        selectedCategoryIds = Set(categories.map(\.id))
                        hasEditedFilter = true
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                    Text("|")
                        .foregroundStyle(.secondary)

                    Button("Clear all") {
                        selectedCategoryIds.removeAll()
                        hasEditedFilter = true
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                    Spacer()
                }
                .padding(.horizontal)
                .padding(.top, 6)

                List {
                    ForEach(categories) { category in
                        Button {
                            if selectedCategoryIds.contains(category.id) {
                                selectedCategoryIds.remove(category.id)
                            } else {
                                selectedCategoryIds.insert(category.id)
                            }
                            hasEditedFilter = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: selectedCategoryIds.contains(category.id) ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(selectedCategoryIds.contains(category.id) ? .blue : .secondary)
                                CategoryIconView(icon: category.icon, color: Color(hex: category.color), size: 14)
                                    .frame(width: 18)
                                Text(category.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Filter categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
