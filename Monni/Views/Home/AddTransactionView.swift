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
    @State private var showSaveError = false
    @State private var saveErrorMessage = ""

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

                if categories.isEmpty {
                    VStack(spacing: 8) {
                        Text("No categories yet.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Create default categories") {
                            try? SeedService.ensureDefaultCategories(context: modelContext)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal)
                } else {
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
                if editingTransaction != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .destructive) {
                            guard let editingTransaction else { return }
                            do {
                                try TransactionService.delete(editingTransaction, context: modelContext)
                                NotificationCenter.default.post(name: .transactionsDidChange, object: nil)
                                onSaved()
                                dismiss()
                            } catch {
                                print("AddTransactionView delete error: \(error)")
                            }
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        do {
                            try viewModel.save(editing: editingTransaction, context: modelContext)
                            if hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            NotificationCenter.default.post(name: .transactionsDidChange, object: nil)
                            onSaved()
                            dismiss()
                        } catch AddTransactionViewModel.ValidationError.invalidAmount {
                            saveErrorMessage = "Enter a valid amount."
                            showSaveError = true
                        } catch AddTransactionViewModel.ValidationError.missingCategory {
                            saveErrorMessage = "Select a category."
                            showSaveError = true
                        } catch {
                            print("AddTransactionView save error: \(error)")
                            saveErrorMessage = "Unable to save the transaction."
                            showSaveError = true
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(categories.isEmpty || Double(viewModel.amountText.replacingOccurrences(of: ",", with: ".")) == nil)
                }
            }
            .onAppear {
                try? SeedService.ensureDefaultCategories(context: modelContext)
                if let editingTransaction {
                    viewModel.prefill(with: editingTransaction)
                } else {
                    viewModel.selectedCategoryId = categories.first?.id
                }
                amountFocused = true
            }
            .onChange(of: categories.count) { _, _ in
                if viewModel.selectedCategoryId == nil {
                    viewModel.selectedCategoryId = categories.first?.id
                }
            }
            .alert("Transaction", isPresented: $showSaveError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveErrorMessage)
            }
        }
    }
}
