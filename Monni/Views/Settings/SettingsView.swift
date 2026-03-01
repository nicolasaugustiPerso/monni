import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.name) private var categories: [Category]
    @Query private var transactions: [ExpenseTransaction]

    @AppStorage("faceIDEnabled") private var faceIDEnabled = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("categoryBudgetsGlobalJSON") private var categoryBudgetsGlobalJSON = "{}"
    @AppStorage("categoryBudgetsMonthlyJSON") private var categoryBudgetsMonthlyJSON = "{}"

    @State private var exportURL: URL?
    @State private var exportPresented = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Preferences") {
                    Toggle("Face ID", isOn: $faceIDEnabled)
                    Toggle("Haptics", isOn: $hapticsEnabled)

                    Text("Haptics = small vibration feedback on key actions (save/delete).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Categories") {
                    NavigationLink {
                        HandleCategoriesView()
                    } label: {
                        Label("Handle categories", systemImage: "square.grid.2x2")
                    }

                    NavigationLink {
                        CategoryBudgetsView()
                    } label: {
                        Label("Set budget per category", systemImage: "target")
                    }
                }

                Section("Data") {
                    Button("Export CSV") {
                        exportURL = exportCSV()
                        exportPresented = exportURL != nil
                    }

                    Button("Reset data", role: .destructive) {
                        resetAllData()
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MonniPageTitleView(title: "Settings", icon: "gearshape.fill")
                }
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
}

private struct HandleCategoriesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.name) private var categories: [Category]
    @AppStorage("insightsMonthlyHoverTopCount") private var insightsMonthlyHoverTopCount = 4

    @State private var showAddCategoryForm = false
    @State private var showIconPicker = false
    @State private var newCategoryName = ""
    @State private var newCategoryIcon = "tag.fill"
    @State private var newCategoryColor = "#3A86FF"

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
    }

    private func addCategory() {
        let trimmedName = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let icon = newCategoryIcon.trimmingCharacters(in: .whitespacesAndNewlines)
        let color = newCategoryColor.trimmingCharacters(in: .whitespacesAndNewlines)

        let category = Category(
            name: trimmedName,
            icon: icon.isEmpty ? "tag.fill" : icon,
            color: color.isEmpty ? "#3A86FF" : color
        )
        modelContext.insert(category)
        try? modelContext.save()

        newCategoryName = ""
        newCategoryIcon = "tag.fill"
        newCategoryColor = "#3A86FF"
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
            return "#3A86FF"
        }
        return String(
            format: "#%02lX%02lX%02lX",
            lroundf(Float(red * 255)),
            lroundf(Float(green * 255)),
            lroundf(Float(blue * 255))
        )
        #else
        return "#3A86FF"
        #endif
    }
}

private struct CategoryBudgetsView: View {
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
                                set: { budgetDrafts[category.id] = $0 }
                            )
                        )
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 88)
                        .onSubmit {
                            saveBudget(for: category.id)
                        }

                        Button {
                            saveBudget(for: category.id)
                        } label: {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.blue)
                        }
                        .buttonStyle(.plain)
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
        return formatter.string(from: Date())
    }

    private var currentMonthLabel: String {
        MonniFormatters.monthYear.string(from: Date())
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

    private func saveBudget(for categoryId: UUID) {
        let raw = (budgetDrafts[categoryId] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if budgetScope == .allMonths {
            var map = decodeBudgetMap(categoryBudgetsGlobalJSON)
            upsertBudget(raw: raw, key: categoryId.uuidString, map: &map)
            categoryBudgetsGlobalJSON = encodeBudgetMap(map)
        } else {
            var map = decodeBudgetMap(categoryBudgetsMonthlyJSON)
            upsertBudget(raw: raw, key: "\(currentMonthKey)|\(categoryId.uuidString)", map: &map)
            categoryBudgetsMonthlyJSON = encodeBudgetMap(map)
        }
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
