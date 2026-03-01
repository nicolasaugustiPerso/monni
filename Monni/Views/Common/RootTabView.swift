import SwiftUI
import SwiftData
import UIKit

struct RootTabView: View {
    enum MainTab: Int {
        case home = 0
        case insights = 1
        case centerSpacer = 2
        case spacer = 3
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

                Color.clear
                    .tabItem {
                        Label("Later", systemImage: "ellipsis.circle")
                    }
                    .tag(MainTab.spacer)

                SettingsView()
                    .tabItem {
                        Label("Settings", systemImage: "gearshape.fill")
                    }
                    .tag(MainTab.settings)
            }
            .tint(monniForestGreen)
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
                            .fill(monniForestGreen)
                    )
            }
            .padding(.bottom, 35)
            .accessibilityLabel("Add")
        }
        .onChange(of: selectedTab) { _, newValue in
            if newValue == .centerSpacer || newValue == .spacer {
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
                try RecurringService.generatePendingTransactions(
                    recurringItems: recurringItems,
                    existingTransactions: allTransactions,
                    referenceDate: Date(),
                    context: modelContext
                )
            } catch {
                print("RootTabView init error: \(error)")
            }
        }
    }

    private func configureTabBarItemsAlignment() {
        UITabBarItem.appearance().imageInsets = UIEdgeInsets(top: -3, left: 0, bottom: 3, right: 0)
        UITabBarItem.appearance().titlePositionAdjustment = UIOffset(horizontal: 0, vertical: -2)
    }
}
