import SwiftUI

/// Shown once, after updating to 4.0, to people who already had the app. It covers what the app
/// can't show by itself: the new name, lessons starting over, and bookmarks being safe.
struct UpdatePage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    private var foreground: Color { colorScheme == .light ? AppColors.lightPeacock : AppColors.parchment }
    private var background: LinearGradient { colorScheme == .light ? AppColors.parchment.linearGradient : AppColors.peacockBackground }
    private var buttonText: Color { colorScheme == .light ? AppColors.parchment : AppColors.greenPeacock }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                AppIconHeader()
                    .padding(.top, 24)
                VStack(spacing: 12) {
                    Text("Sattva is now Sattvic")
                        .font(.custom(Fonts.verseFontName, size: 32))
                        .fontWeight(.semibold)
                        .accessibilityAddTraits(.isHeader)
                    Text("A new name, a new look, and clearer lessons and guidance.")
                        .font(.custom(Fonts.supportingFontName, size: 18))
                        .opacity(0.8)
                }
                .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 22) {
                    row("book", "Lessons, explained", "Every lesson is rewritten, with a plain explanation after its verses.")
                    row("character.book.closed", "Word definitions", "Tap a dotted word to see what it means.")
                    row("paintpalette", "A new color picker", "Touch any color, then choose the feeling closest to yours.")
                }

                Text("Weekly lessons start again from the first one. Your bookmarks are all still here.")
                    .font(.custom(Fonts.supportingFontName, size: 16))
                    .opacity(0.8)
                    .multilineTextAlignment(.center)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button("Continue") {
                OnboardingState.markUpdateSeen()
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle(accent: foreground, foreground: buttonText, fullWidth: true))
            .padding(20)
            .background { background.ignoresSafeArea() } // hides text scrolled under it at large sizes
        }
        .foregroundStyle(foreground)
        .background { background.ignoresSafeArea() }
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 22))
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.custom(Fonts.verseFontName, size: 21))
                    .fontWeight(.semibold)
                Text(detail)
                    .font(.custom(Fonts.supportingFontName, size: 16))
                    .opacity(0.8)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    UpdatePage()
}
