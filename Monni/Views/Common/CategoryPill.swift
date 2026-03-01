import SwiftUI

struct CategoryPill: View {
    let category: Category
    let selected: Bool

    var body: some View {
        HStack(spacing: 6) {
            CategoryIconView(icon: category.icon, color: selected ? Color.white : Color.primary, size: 13)
            Text(category.name)
                .lineLimit(1)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(selected ? Color(hex: category.color) : Color.secondary.opacity(0.15))
        .foregroundStyle(selected ? Color.white : Color.primary)
        .clipShape(Capsule())
    }
}
