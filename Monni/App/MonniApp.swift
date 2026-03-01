import SwiftUI
import SwiftData
import UIKit

@main
struct MonniApp: App {
    init() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        let forest = UIColor(red: 34 / 255, green: 139 / 255, blue: 34 / 255, alpha: 1)
        appearance.titleTextAttributes = [.foregroundColor: forest]
        appearance.largeTitleTextAttributes = [.foregroundColor: forest]

        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
        }
        .modelContainer(for: [ExpenseTransaction.self, Category.self, RecurringTransaction.self])
    }
}
