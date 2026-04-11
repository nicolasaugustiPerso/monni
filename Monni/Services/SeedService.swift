import Foundation
import SwiftData

enum SeedService {
    static func ensureDefaultCategories(context: ModelContext) throws {
        let existing: [Category]
        do {
            existing = try context.fetch(FetchDescriptor<Category>())
        } catch {
            print("SeedService fetch error: \(error)")
            existing = []
        }
        guard existing.isEmpty else { return }

        let defaults: [Category] = [
            .init(name: "Food", icon: "fork.knife", color: "#FF6B6B"),
            .init(name: "Transport", icon: "car.fill", color: "#4ECDC4"),
            .init(name: "Shopping", icon: "bag.fill", color: "#1A535C"),
            .init(name: "Health", icon: "heart.fill", color: "#FF9F1C"),
            .init(name: "Leisure", icon: "gamecontroller.fill", color: "#2EC4B6"),
            .init(name: "Bills", icon: "doc.text.fill", color: "#E71D36")
        ]

        defaults.forEach { context.insert($0) }
        do {
            try context.save()
        } catch {
            print("SeedService save error: \(error)")
        }
    }
}
