import SwiftUI

struct CategoryIconView: View {
    let icon: String
    let color: Color
    var size: CGFloat = 16

    var body: some View {
        Group {
            if icon.isEmojiLike {
                Text(icon)
                    .font(.system(size: size))
            } else {
                Image(systemName: icon)
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(color)
            }
        }
        .frame(width: size + 2, height: size + 2)
    }
}

private extension String {
    var isEmojiLike: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count <= 5 else { return false }
        return scalar.properties.isEmojiPresentation || scalar.properties.isEmoji
    }
}
