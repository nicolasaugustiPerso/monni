import SwiftUI
import SwiftData
import UIKit
import Foundation

@main
struct MonniApp: App {
    init() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        let primaryUIColor = UIColor(red: 223 / 255, green: 187 / 255, blue: 0, alpha: 1)
        appearance.titleTextAttributes = [.foregroundColor: primaryUIColor]
        appearance.largeTitleTextAttributes = [.foregroundColor: primaryUIColor]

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

extension Notification.Name {
    static let transactionsDidChange = Notification.Name("transactionsDidChange")
}
