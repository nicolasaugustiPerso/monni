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

    enum EvolutionRange: Int, CaseIterable, Identifiable {
        case three = 3
        case six = 6
        case nine = 9
        case twelve = 12

        var id: Int { rawValue }
        var title: String { "\(rawValue)" }
    }

    enum WeeklyChartMode: String, CaseIterable, Identifiable {
        case all = "All"
        case splitByCategory = "Split by category"

        var id: String { rawValue }
    }

    enum ComparisonMode: String, CaseIterable, Identifiable {
        case month = "Compare month"
        case average = "Average of last"

        var id: String { rawValue }
    }

    enum ComparisonWindow: String, CaseIterable, Identifiable {
        case mtd = "MTD"
        case full = "Full month"

        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.name) private var categories: [Category]
    @Query private var recurringItems: [RecurringTransaction]
    @StateObject private var viewModel = InsightsViewModel()
    @State private var selectedMonthlyPoint: DailyCumulativePoint?
    @State private var selectedAnnualPoint: DailyCumulativePoint?
    @State private var selectedCategoryIds: Set<UUID> = []
    @State private var filterSheetPresented = false
    @State private var hasEditedFilter = false
    @State private var monthlyChartMode: MonthlyChartMode = .all
    @State private var weeklyChartMode: WeeklyChartMode = .all
    @State private var annualChartMode: AnnualChartMode = .annual
    @State private var annualEvolutionRange: EvolutionRange = .six
    @State private var comparisonMode: ComparisonMode = .month
    @State private var comparisonWindow: ComparisonWindow = .mtd
    @State private var comparisonMonthDate: Date = Calendar.current.date(byAdding: .month, value: -1, to: Date().startOfMonth) ?? Date().startOfMonth
    @State private var comparisonAverageSheetPresented = false
    @AppStorage("insightsComparisonLookbackMonths") private var comparisonLookbackMonths = 3
    @AppStorage("insightsMonthlyHoverTopCount") private var monthlyHoverTopCount = 4
    @AppStorage("insightsWeeklyLookbackWeeks") private var weeklyLookbackWeeks = 8
    @AppStorage("insightsWeeklyIncludeRecurring") private var weeklyIncludeRecurring = false
    @AppStorage("insightsForecastLookbackWeeks") private var insightsForecastLookbackWeeks = 4

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Text("Insights")
                            .font(.title.weight(.bold))
                            .foregroundStyle(.black)
                        Spacer()
                    }

                    Picker("Scope", selection: $viewModel.selectedScope) {
                        ForEach(InsightsViewModel.Scope.allCases) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)

                    if shouldShowCategoryFilterControls {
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
                    }

                    switch viewModel.selectedScope {
                    case .monthly:
                        monthlyContent
                    case .weekly:
                        weeklyContent
                    case .annual:
                        annualContent
                    case .comparison:
                        comparisonContent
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
            .onAppear {
                viewModel.reload(context: modelContext)
                initializeSelectionIfNeeded()
            }
            .onChange(of: categories.count) { _, _ in
                initializeSelectionIfNeeded()
            }
            .onChange(of: viewModel.monthDate) { _, _ in
                comparisonMonthDate = clampedComparisonMonth(currentMonth: viewModel.monthDate, comparisonMonth: comparisonMonthDate)
            }
            .onReceive(NotificationCenter.default.publisher(for: .transactionsDidChange)) { _ in
                viewModel.reload(context: modelContext)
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
        let dailyAverage = AnalyticsService.dailyAverage(
            transactions: monthly,
            in: monthlyAverageInterval
        )
        let transactionCount = monthly.count
        let avgPerTransaction = transactionCount > 0 ? total / Double(transactionCount) : 0
        let cumulativePoints = monthlyActualPoints(
            transactions: monthly,
            interval: viewModel.currentMonthInterval
        )
        let forecastPoints = monthlyForecastPoints(
            interval: viewModel.currentMonthInterval,
            actualPoints: cumulativePoints,
            monthlyTransactions: monthly
        )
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
                        forecastPoints: forecastPoints,
                        selectedPoint: $selectedMonthlyPoint,
                        lastPoint: lastPoint,
                        forecastEndPoint: forecastPoints.last,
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

    private var weeklyContent: some View {
        let interval = weeklyInterval(weeks: weeklyLookbackWeeks)
        let weeklyFiltered = filteredTransactions(from: viewModel.allTransactions)
            .filter { interval.contains($0.date) }
        let weeklyTransactions = weeklyIncludeRecurring
            ? weeklyFiltered
            : weeklyFiltered.filter { !isRecurringTransaction($0) }
        let totalsByWeekday = weekdayTotals(from: weeklyTransactions, in: interval)
        let weekdayOccurrences = weekdayOccurrences(in: interval)
        let allPoints = weeklyAveragePoints(
            totalsByWeekday: totalsByWeekday,
            weekdayOccurrences: weekdayOccurrences
        )
        let splitPoints = weeklySplitByCategoryPoints(
            transactions: weeklyTransactions,
            interval: interval
        )
        let splitLegendItems = weeklySplitLegendItems(from: splitPoints)
        let legendDisplayItems = splitLegendItems.map {
            LegendDisplayItem(id: $0.id.uuidString, label: $0.label, color: $0.color)
        }
        let yUpper = normalizedYUpperBound(maxValue: allPoints.map(\.average).max() ?? 0)
        let splitYUpper = normalizedYUpperBound(maxValue: splitPoints.map(\.average).max() ?? 0)

        return VStack(alignment: .leading, spacing: 16) {
            Text("Weekly Overview")
                .font(.headline)

            Stepper(
                "Last \(weeklyLookbackWeeks) week\(weeklyLookbackWeeks > 1 ? "s" : "")",
                value: $weeklyLookbackWeeks,
                in: 1...26
            )
            .font(.subheadline)

            Toggle("Include recurring", isOn: $weeklyIncludeRecurring)
                .font(.subheadline)

            Picker("Weekly chart mode", selection: $weeklyChartMode) {
                ForEach(WeeklyChartMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if weeklyChartMode == .splitByCategory {
                splitLegend(items: legendDisplayItems)
                let splitTotals = weeklySplitTotals(from: splitPoints)
                Chart {
                    ForEach(splitPoints) { item in
                        BarMark(
                            x: .value("Weekday", item.weekdayLabel),
                            y: .value("Average", item.average)
                        )
                        .foregroundStyle(by: .value("Category", item.categoryLabel))
                    }

                    ForEach(splitTotals) { item in
                        BarMark(
                            x: .value("Weekday", item.weekdayLabel),
                            y: .value("Total", item.total)
                        )
                        .foregroundStyle(.clear)
                        .annotation(position: .top) {
                            Text(currencyNoDecimalText(item.total))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(height: 260)
                .chartYScale(domain: 0...splitYUpper)
                .chartForegroundStyleScale(
                    domain: splitLegendItems.map(\.label),
                    range: splitLegendItems.map(\.color)
                )
                .chartLegend(.hidden)
            } else {
                Chart(allPoints) { item in
                    BarMark(
                        x: .value("Weekday", item.weekdayLabel),
                        y: .value("Average", item.average)
                    )
                    .foregroundStyle(SecondaryColor.gradient)
                    .annotation(position: .top) {
                        Text(currencyNoDecimalText(item.average))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(height: 260)
                .chartYScale(domain: 0...yUpper)
            }
        }
    }

    private var annualContent: some View {
        let annual = viewModel.annualTransactions
        let total = AnalyticsService.monthlyTotal(transactions: annual)
        let dailyAverage = AnalyticsService.dailyAverage(transactions: annual, in: ytdInterval)
        let transactionCount = annual.count
        let avgPerTransaction = transactionCount > 0 ? total / Double(transactionCount) : 0
        let ytdPoints = cumulativePoints(for: annual, interval: ytdInterval)
        let splitPoints = splitByMonthPoints(for: annual, year: currentYear)
        let evolutionPoints = trailingMonthlyTotals(
            transactions: viewModel.allTransactions,
            months: annualEvolutionRange.rawValue
        )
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
            Text("Evolution Overview")
                .font(.headline)

            Picker("Evolution range", selection: $annualEvolutionRange) {
                ForEach(EvolutionRange.allCases) { range in
                    Text(range.title).tag(range)
                }
            }
            .pickerStyle(.segmented)

            Chart(evolutionPoints) { item in
                BarMark(
                    x: .value("Month", item.monthLabel),
                    y: .value("Total", item.total)
                )
                .foregroundStyle(SecondaryColor.gradient)
                .annotation(position: .top) {
                    Text(currencyNoDecimalText(item.total))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 220)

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

    private var comparisonContent: some View {
        let calendar = Calendar.current
        let referenceDay = calendar.component(.day, from: Date())
        let currentMonthLabel = MonniFormatters.monthYear.string(from: viewModel.monthDate)
        let currentInterval = monthInterval(
            for: viewModel.monthDate,
            window: comparisonWindow,
            referenceDay: referenceDay
        )
        let currentTransactions = filteredTransactions(from: viewModel.allTransactions)
            .filter { currentInterval.contains($0.date) }

        let comparisonInterval = monthInterval(
            for: comparisonMonthDate,
            window: comparisonWindow,
            referenceDay: referenceDay
        )

        let comparisonTotals = comparisonCategoryTotals(
            currentInterval: currentInterval,
            comparisonInterval: comparisonInterval,
            currentTransactions: currentTransactions
        )

        return VStack(alignment: .leading, spacing: 16) {
            Text("Comparison")
                .font(.headline)

            Picker("Comparison window", selection: $comparisonWindow) {
                ForEach(ComparisonWindow.allCases) { window in
                    Text(window.rawValue).tag(window)
                }
            }
            .pickerStyle(.segmented)

            comparisonCategoryTable(
                rows: comparisonTotals.rows,
                currentTotal: comparisonTotals.currentTotal,
                comparisonTotal: comparisonTotals.comparisonTotal,
                currentMonthLabel: currentMonthLabel
            )
        }
        .sheet(isPresented: $comparisonAverageSheetPresented) {
            NavigationStack {
                VStack(spacing: 16) {
                    Text("Average of last months")
                        .font(.headline)

                    Stepper(
                        "Last \(comparisonLookbackMonths) month\(comparisonLookbackMonths > 1 ? "s" : "")",
                        value: $comparisonLookbackMonths,
                        in: 1...12
                    )
                    .font(.subheadline)

                    Spacer()
                }
                .padding()
                .navigationTitle("Average")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { comparisonAverageSheetPresented = false }
                            .fontWeight(.semibold)
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private func comparisonCategoryTable(
        rows: [ComparisonCategoryRow],
        currentTotal: Double,
        comparisonTotal: Double,
        currentMonthLabel: String
    ) -> some View {
        let comparisonLabel: String = comparisonMode == .average
            ? "Avg (\(comparisonLookbackMonths))"
            : MonniFormatters.monthYear.string(from: comparisonMonthDate)

        let monthOptions = recentMonthOptions(maxMonths: 24, upTo: Date())
        let comparisonOptions = recentMonthOptions(maxMonths: 24, upTo: viewModel.monthDate)

        VStack(spacing: 8) {
            HStack {
                Text("Category")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.black)
                Spacer()
                Menu {
                    ForEach(monthOptions, id: \.self) { option in
                        Button(MonniFormatters.monthYear.string(from: option)) {
                            viewModel.monthDate = option
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(currentMonthLabel)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.black)
                    .frame(width: 110, alignment: .trailing)
                }

                Menu {
                    ForEach(comparisonOptions, id: \.self) { option in
                        Button(MonniFormatters.monthYear.string(from: option)) {
                            comparisonMode = .month
                            comparisonMonthDate = clampedComparisonMonth(
                                currentMonth: viewModel.monthDate,
                                comparisonMonth: option
                            )
                        }
                    }
                    Divider()
                    Button("Average…") {
                        comparisonMode = .average
                        comparisonAverageSheetPresented = true
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(comparisonLabel)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.black)
                    .frame(width: 110, alignment: .trailing)
                }
            }

            comparisonTotalRow(
                current: currentTotal,
                comparison: comparisonTotal,
                currentLabel: "Total"
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            Divider()

            ForEach(rows) { row in
                HStack(spacing: 12) {
                    CategoryIconView(icon: row.icon, color: row.color, size: 14)
                    Text(row.name)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(currencyText(row.current))
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 90, alignment: .trailing)
                    Text(currencyText(row.comparison))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: 90, alignment: .trailing)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(row.current > row.comparison ? Color.red.opacity(0.12) : Color.green.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    @ViewBuilder
    private func comparisonTotalRow(
        current: Double,
        comparison: Double,
        currentLabel: String
    ) -> some View {
        let isHigher = current > comparison
        return HStack(spacing: 12) {
            Text(currentLabel)
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text(currencyText(current))
                .font(.subheadline.weight(.semibold))
                .frame(width: 90, alignment: .trailing)
            Text(currencyText(comparison))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 90, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(isHigher ? Color.red.opacity(0.12) : Color.green.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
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
            .foregroundStyle(SecondaryColor.gradient)

            if item.id == lastPoint?.id {
                PointMark(
                    x: .value("Day", item.date),
                    y: .value("Cumulative", item.total)
                )
                .foregroundStyle(SecondaryColor)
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
                .foregroundStyle(SecondaryColor)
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
        forecastPoints: [MonthlyForecastPoint],
        selectedPoint: Binding<DailyCumulativePoint?>,
        lastPoint: DailyCumulativePoint?,
        forecastEndPoint: MonthlyForecastPoint?,
        monthlyTransactions: [ExpenseTransaction],
        interval: DateInterval
    ) -> some View {
        let domain = monthXDomain(for: interval)
        let maxActual = points.map(\.total).max() ?? 0
        let maxForecast = forecastPoints.map(\.total).max() ?? 0
        let yUpper = normalizedYUpperBound(maxValue: max(maxActual, maxForecast))

        return Chart {
            ForEach(points) { item in
                LineMark(
                    x: .value("Day", item.date),
                    y: .value("Cumulative", item.total),
                    series: .value("Series", "Actual")
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(by: .value("Series", "Actual"))

                if item.id == lastPoint?.id {
                    PointMark(
                        x: .value("Day", item.date),
                        y: .value("Cumulative", item.total)
                    )
                    .foregroundStyle(.black)
                    .annotation(position: .top) {
                        Text(currencyNoDecimalText(item.total))
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.secondary.opacity(0.12))
                            .clipShape(Capsule())
                    }
                }
            }

            ForEach(forecastPoints) { item in
                LineMark(
                    x: .value("Day", item.date),
                    y: .value("Forecast", item.total),
                    series: .value("Series", "Forecast")
                )
                .interpolationMethod(.linear)
                .lineStyle(StrokeStyle(lineWidth: 3, dash: [10, 6]))
                .foregroundStyle(by: .value("Series", "Forecast"))

                if item.id == forecastEndPoint?.id {
                    PointMark(
                        x: .value("Day", item.date),
                        y: .value("Forecast end", item.total)
                    )
                    .foregroundStyle(Color.gray.opacity(0.9))
                    .annotation(position: .top) {
                        Text(currencyNoDecimalText(item.total))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.gray)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.gray.opacity(0.15))
                            .clipShape(Capsule())
                    }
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
                .foregroundStyle(.black)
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
        .chartForegroundStyleScale(
            domain: ["Actual", "Forecast"],
            range: [Color.black, Color.gray.opacity(0.9)]
        )
        .chartLegend(.hidden)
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

    private func currencyNoDecimalText(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = .current
        formatter.maximumFractionDigits = 0
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "0"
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

    private var monthlyAverageInterval: DateInterval {
        let calendar = Calendar.current
        let monthStart = calendar.startOfDay(for: viewModel.currentMonthInterval.start)
        let monthEnd = viewModel.currentMonthInterval.end

        let now = Date()
        let todayStart = calendar.startOfDay(for: now)
        let currentMonthStart = calendar.startOfDay(for: now.startOfMonth)

        // For current month: divide by elapsed days only (from month start until today inclusive).
        if monthStart == currentMonthStart {
            let elapsedEnd = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? monthEnd
            return DateInterval(start: monthStart, end: min(elapsedEnd, monthEnd))
        }

        // For past/future months: keep full month interval.
        return DateInterval(start: monthStart, end: monthEnd)
    }

    private func monthlyForecastPoints(
        interval: DateInterval,
        actualPoints: [DailyCumulativePoint],
        monthlyTransactions: [ExpenseTransaction]
    ) -> [MonthlyForecastPoint] {
        guard !actualPoints.isEmpty else { return [] }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let scopedMonthlyTransactions = monthlyTransactions
            .filter { interval.contains($0.date) && calendar.startOfDay(for: $0.date) <= today }
        guard let lastDataDay = scopedMonthlyTransactions
            .map({ calendar.startOfDay(for: $0.date) })
            .max() else {
            return []
        }

        guard let startPoint = actualPoints.first(where: { $0.date == lastDataDay }) else { return [] }
        let monthEndDay = calendar.startOfDay(for: interval.end.addingTimeInterval(-1))
        let lookbackWeeks = max(1, min(insightsForecastLookbackWeeks, 12))
        let lookbackStart = calendar.date(
            byAdding: .day,
            value: -((lookbackWeeks * 7) - 1),
            to: lastDataDay
        ) ?? lastDataDay
        let lookbackInterval = DateInterval(
            start: calendar.startOfDay(for: lookbackStart),
            end: calendar.date(byAdding: .day, value: 1, to: lastDataDay) ?? lastDataDay
        )

        let history = filteredTransactions(from: viewModel.allTransactions).filter { tx in
            lookbackInterval.contains(tx.date) &&
            tx.amount > 0 &&
            !isRecurringTransaction(tx)
        }

        let avgByWeekday = averageExpenseByWeekday(transactions: history, interval: lookbackInterval)
        var running = startPoint.total
        var cursor = startPoint.date
        var forecast: [MonthlyForecastPoint] = [
            MonthlyForecastPoint(date: startPoint.date, total: startPoint.total)
        ]

        while cursor < monthEndDay {
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            let weekday = weekdayIndexMondayFirst(for: nextDay)
            let averageExpense = avgByWeekday[weekday, default: 0]
            let recurringValue = recurringAmount(on: nextDay, categoryFilter: selectedCategoryIds)
            running += averageExpense + recurringValue
            forecast.append(MonthlyForecastPoint(date: nextDay, total: running))
            cursor = nextDay
        }

        return forecast.count > 1 ? forecast : []
    }

    private func monthlyActualPoints(
        transactions: [ExpenseTransaction],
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
        let maxEnd = min(today, calendar.startOfDay(for: intervalLastDay))
        guard start <= maxEnd else { return [] }

        // Monthly "actual" stops at the last day with data so forecast can start right after.
        let lastDataDay = grouped.keys.filter { $0 <= maxEnd }.max() ?? maxEnd
        guard start <= lastDataDay else { return [] }

        var points: [DailyCumulativePoint] = []
        var runningTotal = 0.0
        var current = start

        while current <= lastDataDay {
            runningTotal += grouped[current] ?? 0
            points.append(DailyCumulativePoint(date: current, total: runningTotal))
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
        }

        return points
    }

    private func averageExpenseByWeekday(
        transactions: [ExpenseTransaction],
        interval: DateInterval
    ) -> [Int: Double] {
        let totals = weekdayTotals(from: transactions, in: interval)
        let occurrences = weekdayOccurrences(in: interval)
        var averages: [Int: Double] = [:]

        for weekday in 1...7 {
            let total = totals[weekday, default: 0]
            let count = max(1, occurrences[weekday, default: 0])
            averages[weekday] = total / Double(count)
        }

        return averages
    }

    private func recurringAmount(on day: Date, categoryFilter: Set<UUID>) -> Double {
        guard !categoryFilter.isEmpty else { return 0 }
        return recurringItems.reduce(0) { partial, recurring in
            guard categoryFilter.contains(recurring.categoryId) else { return partial }
            return partial + (recurringOccurs(recurring, on: day) ? recurring.amount : 0)
        }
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

    private var shouldShowCategoryFilterControls: Bool {
        viewModel.selectedScope == .monthly ||
        viewModel.selectedScope == .weekly ||
        viewModel.selectedScope == .comparison
    }

    private func weeklyInterval(weeks: Int) -> DateInterval {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let clampedWeeks = max(1, min(weeks, 52))
        let start = calendar.date(
            byAdding: .day,
            value: -((clampedWeeks * 7) - 1),
            to: today
        ) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return DateInterval(start: start, end: end)
    }

    private func weekdayIndexMondayFirst(for date: Date) -> Int {
        let weekday = Calendar.current.component(.weekday, from: date) // 1=Sun ... 7=Sat
        return ((weekday + 5) % 7) + 1 // 1=Mon ... 7=Sun
    }

    private var weekdaySymbolsMondayFirst: [String] {
        let symbols = Calendar.current.shortWeekdaySymbols
        guard symbols.count == 7 else { return ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"] }
        return [symbols[1], symbols[2], symbols[3], symbols[4], symbols[5], symbols[6], symbols[0]]
    }

    private func weekdayOccurrences(in interval: DateInterval) -> [Int: Int] {
        let calendar = Calendar.current
        var counts: [Int: Int] = [:]
        var day = calendar.startOfDay(for: interval.start)
        let endExclusive = interval.end

        while day < endExclusive {
            let index = weekdayIndexMondayFirst(for: day)
            counts[index, default: 0] += 1
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        return counts
    }

    private func weekdayTotals(
        from transactions: [ExpenseTransaction],
        in interval: DateInterval
    ) -> [Int: Double] {
        let filtered = transactions.filter { interval.contains($0.date) }
        var totals: [Int: Double] = [:]

        for tx in filtered {
            let index = weekdayIndexMondayFirst(for: tx.date)
            totals[index, default: 0] += tx.amount
        }

        return totals
    }

    private func weeklyAveragePoints(
        totalsByWeekday: [Int: Double],
        weekdayOccurrences: [Int: Int]
    ) -> [WeeklyAveragePoint] {
        (1...7).map { index in
            let total = totalsByWeekday[index, default: 0]
            let count = max(1, weekdayOccurrences[index, default: 0])
            return WeeklyAveragePoint(
                weekdayIndex: index,
                weekdayLabel: weekdaySymbolsMondayFirst[index - 1],
                average: total / Double(count)
            )
        }
    }

    private func weeklySplitByCategoryPoints(
        transactions: [ExpenseTransaction],
        interval: DateInterval
    ) -> [WeeklySplitByCategoryPoint] {
        let filtered = transactions.filter { interval.contains($0.date) }
        let weekdayOcc = weekdayOccurrences(in: interval)
        let selectedCategories = categories.filter { selectedCategoryIds.contains($0.id) }
        var points: [WeeklySplitByCategoryPoint] = []

        for category in selectedCategories {
            let categoryTx = filtered.filter { $0.categoryId == category.id }
            let totals = weekdayTotals(from: categoryTx, in: interval)

            for index in 1...7 {
                let total = totals[index, default: 0]
                let count = max(1, weekdayOcc[index, default: 0])
                points.append(
                    WeeklySplitByCategoryPoint(
                        categoryId: category.id,
                        categoryLabel: category.name,
                        weekdayIndex: index,
                        weekdayLabel: weekdaySymbolsMondayFirst[index - 1],
                        average: total / Double(count),
                        color: Color(hex: category.color)
                    )
                )
            }
        }

        return points
    }

    private func weeklySplitLegendItems(from points: [WeeklySplitByCategoryPoint]) -> [CategoryLegendItem] {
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

    private func weeklySplitTotals(from points: [WeeklySplitByCategoryPoint]) -> [WeeklyTotalLabel] {
        let grouped = Dictionary(grouping: points, by: \.weekdayIndex)
        return grouped
            .map { index, items in
                WeeklyTotalLabel(
                    weekdayIndex: index,
                    weekdayLabel: items.first?.weekdayLabel ?? "",
                    total: items.reduce(0) { $0 + $1.average }
                )
            }
            .sorted { $0.weekdayIndex < $1.weekdayIndex }
    }

    private func isRecurringTransaction(_ tx: ExpenseTransaction) -> Bool {
        if tx.isRecurring == true { return true }
        let normalized = tx.note?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return normalized == "auto-generated"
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
        let currentDay = calendar.component(.day, from: Date())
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
                if month == currentMonth && day > currentDay {
                    continue
                }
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

    private func trailingMonthlyTotals(
        transactions: [ExpenseTransaction],
        months: Int
    ) -> [TrailingMonthTotalPoint] {
        let calendar = Calendar.current
        let now = Date()
        let monthSymbols = MonniFormatters.monthYear.shortMonthSymbols ?? calendar.shortMonthSymbols
        let clamped = max(1, min(months, 12))

        var points: [TrailingMonthTotalPoint] = []

        for offset in stride(from: clamped - 1, through: 0, by: -1) {
            guard let monthDate = calendar.date(byAdding: .month, value: -offset, to: now),
                  let monthInterval = calendar.dateInterval(of: .month, for: monthDate) else {
                continue
            }
            let total = transactions
                .filter { monthInterval.contains($0.date) }
                .reduce(0) { $0 + $1.amount }
            let monthIndex = calendar.component(.month, from: monthDate) - 1
            let label = monthSymbols[max(0, min(monthSymbols.count - 1, monthIndex))]

            points.append(
                TrailingMonthTotalPoint(
                    monthStart: monthInterval.start,
                    monthLabel: label,
                    total: total
                )
            )
        }

        return points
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
        let palette: [Color] = [SecondaryColor, .mint, .orange, .pink, .purple, .teal, .indigo, .green, .red, .cyan, .brown, .gray]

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

    private func clampedComparisonMonth(currentMonth: Date, comparisonMonth: Date) -> Date {
        let calendar = Calendar.current
        let maxAllowed = calendar.date(byAdding: .month, value: -1, to: currentMonth.startOfMonth) ?? currentMonth.startOfMonth
        let normalized = comparisonMonth.startOfMonth
        return normalized > maxAllowed ? maxAllowed : normalized
    }

    private func recentMonthOptions(maxMonths: Int, upTo date: Date) -> [Date] {
        let calendar = Calendar.current
        let clamped = max(1, min(maxMonths, 36))
        var options: [Date] = []

        for offset in 0..<clamped {
            guard let month = calendar.date(byAdding: .month, value: -offset, to: date.startOfMonth) else { continue }
            options.append(month.startOfMonth)
        }
        return options
    }

    private func monthInterval(
        for monthDate: Date,
        window: ComparisonWindow,
        referenceDay: Int
    ) -> DateInterval {
        let calendar = Calendar.current
        guard let fullInterval = calendar.dateInterval(of: .month, for: monthDate) else {
            return DateInterval(start: monthDate.startOfMonth, end: monthDate.endOfMonth)
        }
        guard window == .mtd else { return fullInterval }

        let daysInMonth = calendar.range(of: .day, in: .month, for: monthDate)?.count ?? 31
        let clampedDay = max(1, min(referenceDay, daysInMonth))
        let end = calendar.date(byAdding: .day, value: clampedDay, to: fullInterval.start) ?? fullInterval.end
        return DateInterval(start: fullInterval.start, end: min(end, fullInterval.end))
    }

    private func comparisonCategoryTotals(
        currentInterval: DateInterval,
        comparisonInterval: DateInterval,
        currentTransactions: [ExpenseTransaction]
    ) -> ComparisonSummary {
        let currentTotals = categoryTotals(
            transactions: currentTransactions,
            interval: currentInterval
        )

        let comparisonTotals: [UUID: Double]
        if comparisonMode == .month {
            let comparisonTransactions = filteredTransactions(from: viewModel.allTransactions)
                .filter { comparisonInterval.contains($0.date) }
            comparisonTotals = categoryTotals(
                transactions: comparisonTransactions,
                interval: comparisonInterval
            )
        } else {
            comparisonTotals = averageCategoryTotals(
                monthsBack: comparisonLookbackMonths,
                referenceMonth: viewModel.monthDate,
                window: comparisonWindow,
                referenceDay: Calendar.current.component(.day, from: Date())
            )
        }

        let rows = categories
            .filter { selectedCategoryIds.contains($0.id) }
            .map { category in
                ComparisonCategoryRow(
                    id: category.id,
                    name: category.name,
                    icon: category.icon,
                    color: Color(hex: category.color),
                    current: currentTotals[category.id, default: 0],
                    comparison: comparisonTotals[category.id, default: 0]
                )
            }
            .sorted { $0.current > $1.current }

        let currentTotal = currentTotals.values.reduce(0, +)
        let comparisonTotal = comparisonTotals.values.reduce(0, +)
        return ComparisonSummary(currentTotal: currentTotal, comparisonTotal: comparisonTotal, rows: rows)
    }

    private func categoryTotals(
        transactions: [ExpenseTransaction],
        interval: DateInterval
    ) -> [UUID: Double] {
        let scoped = transactions.filter { interval.contains($0.date) }
        return scoped.reduce(into: [:]) { partialResult, tx in
            partialResult[tx.categoryId, default: 0] += tx.amount
        }
    }

    private func averageCategoryTotals(
        monthsBack: Int,
        referenceMonth: Date,
        window: ComparisonWindow,
        referenceDay: Int
    ) -> [UUID: Double] {
        let calendar = Calendar.current
        let clamped = max(1, min(monthsBack, 12))
        var totals: [UUID: Double] = [:]

        for offset in 1...clamped {
            guard let monthDate = calendar.date(byAdding: .month, value: -offset, to: referenceMonth) else { continue }
            let interval = monthInterval(for: monthDate, window: window, referenceDay: referenceDay)
            let transactions = filteredTransactions(from: viewModel.allTransactions)
                .filter { interval.contains($0.date) }
            let monthTotals = categoryTotals(transactions: transactions, interval: interval)
            for (categoryId, amount) in monthTotals {
                totals[categoryId, default: 0] += amount
            }
        }

        return totals.mapValues { $0 / Double(clamped) }
    }
}

private struct DailyCumulativePoint: Identifiable {
    let date: Date
    let total: Double

    var id: Date { date }
}

private struct MonthlyForecastPoint: Identifiable {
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

private struct WeeklyAveragePoint: Identifiable {
    let weekdayIndex: Int
    let weekdayLabel: String
    let average: Double

    var id: Int { weekdayIndex }
}

private struct WeeklySplitByCategoryPoint: Identifiable {
    let categoryId: UUID
    let categoryLabel: String
    let weekdayIndex: Int
    let weekdayLabel: String
    let average: Double
    let color: Color

    var id: String { "\(categoryId.uuidString)-\(weekdayIndex)" }
}

private struct WeeklyTotalLabel: Identifiable {
    let weekdayIndex: Int
    let weekdayLabel: String
    let total: Double

    var id: Int { weekdayIndex }
}

private struct TrailingMonthTotalPoint: Identifiable {
    let monthStart: Date
    let monthLabel: String
    let total: Double

    var id: Date { monthStart }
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

private struct ComparisonCategoryRow: Identifiable {
    let id: UUID
    let name: String
    let icon: String
    let color: Color
    let current: Double
    let comparison: Double
}

private struct ComparisonSummary {
    let currentTotal: Double
    let comparisonTotal: Double
    let rows: [ComparisonCategoryRow]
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
                                    .foregroundStyle(selectedCategoryIds.contains(category.id) ? SecondaryColor : .secondary)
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
