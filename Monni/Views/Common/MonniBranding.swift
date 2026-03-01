import SwiftUI
import UIKit

let monniForestGreen = Color(red: 34 / 255, green: 139 / 255, blue: 34 / 255)

struct MonniTopLogoView: View {
    var body: some View {
        Group {
            if UIImage(named: "MonniLogo") != nil {
                Image("MonniLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 100, height: 50)
            } else {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(monniForestGreen)
            }
        }
        .accessibilityLabel("Monni")
    }
}

struct MonniPageTitleView: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title)
        }
        .font(.headline.weight(.semibold))
        .foregroundStyle(monniForestGreen)
        .fixedSize(horizontal: true, vertical: false)
    }
}
