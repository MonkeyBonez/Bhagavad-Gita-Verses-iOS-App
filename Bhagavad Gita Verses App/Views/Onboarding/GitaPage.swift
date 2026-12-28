import SwiftUI

/// What the Gita is, for someone who has never read it.
struct GitaPage: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("The story behind the Gita")
                .font(.custom(Fonts.verseFontName, size: 32))
                .fontWeight(.semibold)
            Group {
                Text("The Bhagavad Gita begins on a battlefield, where Prince Arjuna is overcome with fear. Krishna, who is God in human form, guides him through it.")
                Text("People have turned to his words ever since.")
            }
            .font(.custom(Fonts.verseFontName, size: 22))
            .lineSpacing(4)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 32)
    }
}

#Preview {
    ZStack {
        AppColors.parchmentSolidAsGradient.ignoresSafeArea()
        GitaPage()
            .foregroundStyle(AppColors.greenPeacock)
    }
}
