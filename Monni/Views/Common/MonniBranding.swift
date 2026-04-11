import SwiftUI
import UIKit

let PrimaryColor = Color(red: 223 / 255, green: 187 / 255, blue: 0)
let SecondaryColor = Color(uiColor: .darkGray)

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
                    .foregroundStyle(PrimaryColor)
            }
        }
        .accessibilityLabel("Monni")
    }
}

struct MonniPageTitleView: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.title2.weight(.bold))
            .foregroundStyle(.black)
    }
}
