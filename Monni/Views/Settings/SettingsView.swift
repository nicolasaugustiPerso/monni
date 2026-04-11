import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.name) private var categories: [Category]
    @Query private var transactions: [ExpenseTransaction]

    @AppStorage("faceIDEnabled") private var faceIDEnabled = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("insightsForecastLookbackWeeks") private var insightsForecastLookbackWeeks = 4
    @AppStorage("categoryBudgetsGlobalJSON") private var categoryBudgetsGlobalJSON = "{}"
    @AppStorage("categoryBudgetsMonthlyJSON") private var categoryBudgetsMonthlyJSON = "{}"

    @State private var exportURL: URL?
    @State private var exportPresented = false
    @State private var shareURL: URL?
    @State private var sharePresented = false
    @State private var importPresented = false
    @State private var importResultMessage = ""
    @State private var showImportResult = false
    @State private var exportErrorMessage = ""
    @State private var showExportError = false
    @State private var showSeedAlert = false
    @State private var seedMessage = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                Text("Settings")
                    .font(.title.weight(.bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                Form {
                    Section("Preferences") {
                        Toggle("Face ID", isOn: $faceIDEnabled)
                    Toggle("Haptics", isOn: $hapticsEnabled)

                    Text("Haptics = small vibration feedback on key actions (save/delete).")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Stepper(
                        "Forecast lookback weeks: \(insightsForecastLookbackWeeks)",
                        value: $insightsForecastLookbackWeeks,
                        in: 1...12
                    )
                }

                    Section("Categories") {
                        NavigationLink {
                            HandleCategoriesView()
                        } label: {
                            Label("Handle categories", systemImage: "square.grid.2x2")
                        }

                        Button("Repair default categories") {
                            do {
                                try SeedService.ensureDefaultCategories(context: modelContext)
                                seedMessage = "Default categories created (or already present)."
                            } catch {
                                seedMessage = "Unable to create default categories."
                            }
                            showSeedAlert = true
                        }

                        NavigationLink {
                            CategoryBudgetsView()
                        } label: {
                            Label("Set budget per category", systemImage: "target")
                        }
                    }

                    Section("Recurring") {
                        NavigationLink {
                            HandleRecurringView()
                        } label: {
                            Label("Handle recurring", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }

                    Section("Data") {
                        Button("Export CSV") {
                            exportURL = exportCSV()
                            exportPresented = exportURL != nil
                        }

                        Button("Share CSV") {
                            guard let url = exportCSV() else {
                                exportErrorMessage = "Unable to generate CSV."
                                showExportError = true
                                return
                            }
                            shareURL = url
                            sharePresented = true
                        }

                        Button("Import CSV") {
                            importPresented = true
                        }

                        Button("Reset data", role: .destructive) {
                            resetAllData()
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    MonniTopLogoView()
                }
            }
            .fileExporter(
                isPresented: $exportPresented,
                document: exportURL.map { CSVDocument(url: $0) },
                contentType: .commaSeparatedText,
                defaultFilename: "monni_export"
            ) { _ in }
            .sheet(isPresented: $sharePresented) {
                if let url = shareURL {
                    ActivityViewController(activityItems: [url])
                }
            }
            .fileImporter(
                isPresented: $importPresented,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    importResultMessage = importCSV(from: url)
                    showImportResult = true
                case .failure(let error):
                    importResultMessage = "Import failed: \(error.localizedDescription)"
                    showImportResult = true
                }
            }
            .alert("CSV Import", isPresented: $showImportResult) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importResultMessage)
            }
            .alert("CSV Export", isPresented: $showExportError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(exportErrorMessage)
            }
            .alert("Categories", isPresented: $showSeedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(seedMessage)
            }
        }
    }

    private func resetAllData() {
        transactions.forEach { modelContext.delete($0) }
        categories.forEach { modelContext.delete($0) }
        try? modelContext.save()
        try? SeedService.ensureDefaultCategories(context: modelContext)

        categoryBudgetsGlobalJSON = "{}"
        categoryBudgetsMonthlyJSON = "{}"
    }

    private func exportCSV() -> URL? {
        let header = "id,amount,date,categoryId,note"
        let rows = transactions.map { tx in
            let note = (tx.note ?? "").replacingOccurrences(of: ",", with: " ")
            return "\(tx.id.uuidString),\(tx.amount),\(tx.date.ISO8601Format()),\(tx.categoryId.uuidString),\(note)"
        }

        let content = ([header] + rows).joined(separator: "\n")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("monni_export.csv")

        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            print("CSV export error: \(error)")
            return nil
        }
    }

    private func importCSV(from url: URL) -> String {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { url.stopAccessingSecurityScopedResource() }
        }

        let content: String
        do {
            content = try String(contentsOf: url, encoding: .utf8)
        } catch {
            return "Unable to read file."
        }

        var rows = content
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !rows.isEmpty else { return "CSV is empty." }

        let delimiter = csvDelimiter(for: rows)
        let header = parseCSVLine(rows[0], delimiter: delimiter).map { $0.lowercased() }
        let hasHeader = header.contains("date") && header.contains("amount") && header.contains("category")
        if hasHeader {
            rows.removeFirst()
        }

        var imported = 0
        var skipped = 0

        var categoryByName: [String: Category] = [:]
        for category in categories {
            categoryByName[category.name.lowercased()] = category
        }

        for row in rows {
            let columns = parseCSVLine(row, delimiter: delimiter)
            let parsed = parseImportRow(columns: columns, hasHeader: hasHeader, header: header)

            guard let date = parsed.date,
                  let amount = parsed.amount,
                  amount > 0,
                  let categoryName = parsed.categoryName,
                  !categoryName.isEmpty else {
                skipped += 1
                continue
            }

            let normalizedCategoryName = categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = normalizedCategoryName.lowercased()
            let category: Category
            if let existing = categoryByName[key] {
                category = existing
            } else {
                let newCategory = Category(
                    name: normalizedCategoryName,
                    icon: "tag.fill",
                    color: "#555555"
                )
                modelContext.insert(newCategory)
                categoryByName[key] = newCategory
                category = newCategory
            }

            let tx = ExpenseTransaction(
                amount: amount,
                date: date,
                categoryId: category.id,
                note: parsed.note?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            )
            modelContext.insert(tx)
            imported += 1
        }

        do {
            try modelContext.save()
            return "Imported \(imported) row(s). Skipped \(skipped)."
        } catch {
            return "Import failed while saving."
        }
    }

    private func parseImportRow(
        columns: [String],
        hasHeader: Bool,
        header: [String]
    ) -> (date: Date?, amount: Double?, categoryName: String?, note: String?) {
        if hasHeader {
            let date = parseDate(valueForKey("date", in: columns, header: header))
            let amount = parseAmount(valueForKey("amount", in: columns, header: header))
            let category = valueForKey("category", in: columns, header: header)
            let note = valueForKey("note", in: columns, header: header)
            return (date, amount, category, note)
        }

        let date = parseDate(columns.count > 0 ? columns[0] : nil)
        let amount = parseAmount(columns.count > 1 ? columns[1] : nil)
        let category = columns.count > 2 ? columns[2] : nil
        let note = columns.count > 3 ? columns[3] : nil
        return (date, amount, category, note)
    }

    private func valueForKey(_ key: String, in columns: [String], header: [String]) -> String? {
        guard let index = header.firstIndex(of: key), index < columns.count else { return nil }
        return columns[index]
    }

    private func parseAmount(_ raw: String?) -> Double? {
        guard let raw else { return nil }
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    private func parseDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let iso = ISO8601DateFormatter().date(from: value) { return iso }

        let formats = ["yyyy-MM-dd", "dd/MM/yyyy", "MM/dd/yyyy", "yyyy-MM-dd HH:mm:ss", "dd-MM-yyyy"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }

    private func csvDelimiter(for rows: [String]) -> Character {
        let sample = rows.prefix(5)
        let commaCount = sample.reduce(0) { $0 + $1.filter { $0 == "," }.count }
        let semicolonCount = sample.reduce(0) { $0 + $1.filter { $0 == ";" }.count }
        return semicolonCount > commaCount ? ";" : ","
    }

    private func parseCSVLine(_ line: String, delimiter: Character) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        var index = line.startIndex

        while index < line.endIndex {
            let char = line[index]

            if char == "\"" {
                if inQuotes {
                    let nextIndex = line.index(after: index)
                    if nextIndex < line.endIndex && line[nextIndex] == "\"" {
                        current.append("\"")
                        index = nextIndex
                    } else {
                        inQuotes = false
                    }
                } else {
                    inQuotes = true
                }
            } else if char == delimiter && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(char)
            }

            index = line.index(after: index)
        }

        fields.append(current)
        return fields.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
}

private struct HandleCategoriesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.name) private var categories: [Category]
    @AppStorage("insightsMonthlyHoverTopCount") private var insightsMonthlyHoverTopCount = 4

    @State private var showAddCategoryForm = false
    @State private var showIconPicker = false
    @State private var newCategoryName = ""
    @State private var newCategoryIcon = "tag.fill"
    @State private var newCategoryColor = "#555555"
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        List {
            Section {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showAddCategoryForm.toggle()
                    }
                } label: {
                    Label("Add a category", systemImage: "plus")
                }

                if showAddCategoryForm {
                    VStack(spacing: 10) {
                        TextField("Name", text: $newCategoryName)
                            .textInputAutocapitalization(.words)

                        HStack(spacing: 10) {
                            Button {
                                showIconPicker = true
                            } label: {
                                CategoryIconView(
                                    icon: newCategoryIcon.isEmpty ? "tag.fill" : newCategoryIcon,
                                    color: Color(hex: newCategoryColor),
                                    size: 22
                                )
                                .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            ColorPicker(
                                "",
                                selection: Binding(
                                    get: { Color(hex: newCategoryColor) },
                                    set: { newCategoryColor = $0.toHexString() }
                                ),
                                supportsOpacity: false
                            )
                            .labelsHidden()
                            .frame(width: 30, height: 30)
                        }

                        HStack {
                            Spacer()
                            Button("Save category") { addCategory() }
                                .fontWeight(.semibold)
                                .disabled(newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                ForEach(categories) { category in
                    HStack(spacing: 10) {
                        CategoryIconView(icon: category.icon, color: Color(hex: category.color), size: 15)
                        Text(category.name)
                        Spacer()
                        Button(role: .destructive) {
                            modelContext.delete(category)
                            try? modelContext.save()
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section("Insights") {
                Stepper(
                    value: $insightsMonthlyHoverTopCount,
                    in: 1...12
                ) {
                    Text("Top categories in hover: \(insightsMonthlyHoverTopCount)")
                }
                Text("Monthly hover shows Top \(insightsMonthlyHoverTopCount), then groups the rest as Other.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Handle categories")
        .sheet(isPresented: $showIconPicker) {
            IconPickerSheet(selectedIcon: $newCategoryIcon)
        }
        .onAppear {
            try? SeedService.ensureDefaultCategories(context: modelContext)
        }
        .alert("Category", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    private func addCategory() {
        let trimmedName = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let icon = newCategoryIcon.trimmingCharacters(in: .whitespacesAndNewlines)
        let color = newCategoryColor.trimmingCharacters(in: .whitespacesAndNewlines)

        let category = Category(
            name: trimmedName,
            icon: icon.isEmpty ? "tag.fill" : icon,
            color: color.isEmpty ? "#555555" : color
        )
        modelContext.insert(category)
        do {
            try modelContext.save()
        } catch {
            errorMessage = "Unable to save category."
            showError = true
            return
        }

        newCategoryName = ""
        newCategoryIcon = "tag.fill"
        newCategoryColor = "#555555"
        showAddCategoryForm = false
    }
}

private struct IconPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedIcon: String

    private let symbols: [String] = [
        "fork.knife", "cup.and.saucer.fill", "cart.fill", "bag.fill", "tshirt.fill",
        "car.fill", "tram.fill", "airplane", "bicycle", "fuelpump.fill",
        "house.fill", "lightbulb.fill", "doc.text.fill", "creditcard.fill", "banknote.fill",
        "heart.fill", "cross.case.fill", "pills.fill", "gamecontroller.fill", "music.note",
        "film.fill", "book.fill", "gift.fill", "tag.fill", "wrench.and.screwdriver.fill",
        "desktopcomputer", "phone.fill", "wifi", "flame.fill", "leaf.fill"
    ]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 5)

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(symbols, id: \.self) { symbol in
                        Button {
                            selectedIcon = symbol
                            dismiss()
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.secondary.opacity(selectedIcon == symbol ? 0.18 : 0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("Choose icon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private extension Color {
    func toHexString() -> String {
        #if canImport(UIKit)
        let uiColor = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "#555555"
        }
        return String(
            format: "#%02lX%02lX%02lX",
            lroundf(Float(red * 255)),
            lroundf(Float(green * 255)),
            lroundf(Float(blue * 255))
        )
        #else
        return "#555555"
        #endif
    }
}

struct CategoryBudgetsView: View {
    enum BudgetScope: String, CaseIterable, Identifiable {
        case allMonths = "All months"
        case thisMonth = "This month"

        var id: String { rawValue }
    }

    @Query(sort: \Category.name) private var categories: [Category]
    @AppStorage("categoryBudgetsGlobalJSON") private var categoryBudgetsGlobalJSON = "{}"
    @AppStorage("categoryBudgetsMonthlyJSON") private var categoryBudgetsMonthlyJSON = "{}"

    @State private var budgetScope: BudgetScope = .allMonths
    @State private var budgetDrafts: [UUID: String] = [:]
    @State private var monthDate: Date = Date().startOfMonth

    var body: some View {
        List {
            Section {
                Picker("Scope", selection: $budgetScope) {
                    ForEach(BudgetScope.allCases) { scope in
                        Text(scope.rawValue).tag(scope)
                    }
                }
                .pickerStyle(.segmented)
            }

            if budgetScope == .thisMonth {
                Section {
                    MonthSwitcherView(
                        month: monthDate,
                        previousAction: {
                            monthDate = Calendar.current.date(byAdding: .month, value: -1, to: monthDate) ?? monthDate
                            reloadBudgetDrafts()
                        },
                        nextAction: {
                            monthDate = Calendar.current.date(byAdding: .month, value: 1, to: monthDate) ?? monthDate
                            reloadBudgetDrafts()
                        }
                    )
                }
            }

            Section {
                ForEach(categories) { category in
                    HStack(spacing: 10) {
                        CategoryIconView(icon: category.icon, color: Color(hex: category.color), size: 14)
                        Text(category.name)
                            .lineLimit(1)
                        Spacer()

                        TextField(
                            "0",
                            text: Binding(
                                get: { budgetDrafts[category.id] ?? "" },
                                set: { budgetDrafts[category.id] = sanitizedBudgetText($0) }
                            )
                        )
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 88)
                        .onChange(of: budgetDrafts[category.id] ?? "") { _, newValue in
                            saveBudget(raw: newValue, for: category.id)
                        }
                    }
                }
            } footer: {
                Text(budgetScope == .allMonths ? "Applied to all months." : "Applied only to \(currentMonthLabel).")
            }
        }
        .navigationTitle("Category budgets")
        .onAppear { reloadBudgetDrafts() }
        .onChange(of: budgetScope) { _, _ in reloadBudgetDrafts() }
        .onChange(of: categories.count) { _, _ in reloadBudgetDrafts() }
    }

    private var currentMonthKey: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: monthDate)
    }

    private var currentMonthLabel: String {
        MonniFormatters.monthYear.string(from: monthDate)
    }

    private func reloadBudgetDrafts() {
        let global = decodeBudgetMap(categoryBudgetsGlobalJSON)
        let monthly = decodeBudgetMap(categoryBudgetsMonthlyJSON)

        var drafts: [UUID: String] = [:]
        for category in categories {
            let key = budgetKey(for: category.id)
            let source = budgetScope == .allMonths ? global : monthly
            if let value = source[key] {
                drafts[category.id] = String(format: "%.2f", value)
            } else {
                drafts[category.id] = ""
            }
        }

        budgetDrafts = drafts
    }

    private func saveBudget(raw: String, for categoryId: UUID) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if budgetScope == .allMonths {
            var map = decodeBudgetMap(categoryBudgetsGlobalJSON)
            upsertBudget(raw: trimmed, key: categoryId.uuidString, map: &map)
            categoryBudgetsGlobalJSON = encodeBudgetMap(map)
        } else {
            var map = decodeBudgetMap(categoryBudgetsMonthlyJSON)
            upsertBudget(raw: trimmed, key: "\(currentMonthKey)|\(categoryId.uuidString)", map: &map)
            categoryBudgetsMonthlyJSON = encodeBudgetMap(map)
        }
    }

    private func sanitizedBudgetText(_ raw: String) -> String {
        let allowed = raw.filter { $0.isNumber || $0 == "." || $0 == "," }
        let normalized = allowed.replacingOccurrences(of: ",", with: ".")
        let parts = normalized.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count > 1 else { return normalized }
        return parts.prefix(2).joined(separator: ".")
    }

    private func upsertBudget(raw: String, key: String, map: inout [String: Double]) {
        let normalized = raw.replacingOccurrences(of: ",", with: ".")
        if let amount = Double(normalized), amount > 0 {
            map[key] = amount
        } else {
            map.removeValue(forKey: key)
        }
    }

    private func budgetKey(for categoryId: UUID) -> String {
        budgetScope == .allMonths
            ? categoryId.uuidString
            : "\(currentMonthKey)|\(categoryId.uuidString)"
    }

    private func decodeBudgetMap(_ json: String) -> [String: Double] {
        guard let data = json.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: Double].self, from: data) else {
            return [:]
        }
        return map
    }

    private func encodeBudgetMap(_ map: [String: Double]) -> String {
        guard let data = try? JSONEncoder().encode(map),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return json
    }
}

private struct HandleRecurringView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \RecurringTransaction.startDate, order: .reverse) private var recurringItems: [RecurringTransaction]
    @Query(sort: \Category.name) private var categories: [Category]

    var body: some View {
        List {
            if recurringItems.isEmpty {
                Text("No recurring expenses yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(recurringItems) { recurring in
                    NavigationLink {
                        RecurringEditorView(recurring: recurring, categories: categories)
                    } label: {
                        RecurringRow(recurring: recurring, category: category(for: recurring.categoryId))
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            modelContext.delete(recurring)
                            try? modelContext.save()
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .navigationTitle("Handle recurring")
    }

    private func category(for id: UUID) -> Category? {
        categories.first { $0.id == id }
    }
}

private struct RecurringRow: View {
    let recurring: RecurringTransaction
    let category: Category?

    var body: some View {
        HStack(spacing: 10) {
            CategoryIconView(
                icon: category?.icon ?? "tag.fill",
                color: Color(hex: category?.color ?? "#555555"),
                size: 14
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(category?.name ?? "Category")
                    .font(.subheadline.weight(.semibold))
                Text("\(recurring.frequency == .weekly ? "Weekly" : "Monthly") · \(MonniFormatters.shortDate.string(from: recurring.startDate))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(MonniFormatters.currency.string(from: NSNumber(value: recurring.amount)) ?? "0")
                .font(.subheadline.weight(.semibold))
        }
    }
}

private struct RecurringEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var recurring: RecurringTransaction
    let categories: [Category]

    var body: some View {
        Form {
            Section("Details") {
                TextField("Amount", value: $recurring.amount, format: .number)
                    .keyboardType(.decimalPad)

                Picker("Category", selection: $recurring.categoryId) {
                    ForEach(categories) { category in
                        Text(category.name).tag(category.id)
                    }
                }

                Picker("Frequency", selection: Binding(
                    get: { recurring.frequency },
                    set: { recurring.frequency = $0 }
                )) {
                    ForEach(RecurrenceFrequency.allCases) { frequency in
                        Text(frequency == .weekly ? "Weekly" : "Monthly").tag(frequency)
                    }
                }

                DatePicker("Start date", selection: $recurring.startDate, displayedComponents: .date)
            }

            Section {
                Button(role: .destructive) {
                    modelContext.delete(recurring)
                    try? modelContext.save()
                    dismiss()
                } label: {
                    Text("Delete recurring")
                }
            }
        }
        .navigationTitle("Edit recurring")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Save") {
                    try? modelContext.save()
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
    }
}

struct CSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    let data: Data

    init(url: URL) {
        self.data = (try? Data(contentsOf: url)) ?? Data()
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct ActivityViewController: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
