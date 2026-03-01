import SwiftUI
import SwiftData
import UIKit

struct AddTransactionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true

    @Query(sort: \Category.name) private var categories: [Category]

    @StateObject private var viewModel = AddTransactionViewModel()
    @FocusState private var amountFocused: Bool

    let editingTransaction: ExpenseTransaction?
    let onSaved: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                TextField("0.00", text: $viewModel.amountText)
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .padding(.top, 12)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(categories) { category in
                            CategoryPill(category: category, selected: viewModel.selectedCategoryId == category.id)
                                .onTapGesture {
                                    viewModel.selectedCategoryId = category.id
                                }
                        }
                    }
                    .padding(.horizontal)
                }

                DatePicker("Date", selection: $viewModel.selectedDate, displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .padding(.horizontal)

                TextField("Note (optional)", text: $viewModel.note, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)

                Toggle("Recurring", isOn: $viewModel.recurringEnabled)
                    .padding(.horizontal)

                if viewModel.recurringEnabled {
                    Picker("Frequency", selection: $viewModel.recurringFrequency) {
                        Text("Weekly").tag(RecurrenceFrequency.weekly)
                        Text("Monthly").tag(RecurrenceFrequency.monthly)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                }

                Spacer()
            }
            .navigationTitle(editingTransaction == nil ? "New Expense" : "Edit Expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        do {
                            try viewModel.save(editing: editingTransaction, context: modelContext)
                            if hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            onSaved()
                            dismiss()
                        } catch {
                            print("AddTransactionView save error: \(error)")
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if let editingTransaction {
                    viewModel.prefill(with: editingTransaction)
                } else {
                    viewModel.selectedCategoryId = categories.first?.id
                }
                amountFocused = true
            }
        }
    }
}
