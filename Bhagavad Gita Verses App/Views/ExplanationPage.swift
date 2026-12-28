import SwiftUI

/// The prewritten explanation of a lesson, as the page after its last verse. The feather sits where
/// the wheel was, and the verse number stays at one height whatever the length of the title. In the
/// guidance flow the text goes from the universal to the personal: it ends with how the lesson meets
/// what the reader came for.
struct ExplanationPage: View {
    let explanation: LessonExplanation
    let colors: PageColors
    let wheelDiameter: CGFloat
    /// Middle of the verse number, from the top of the page.
    let numberY: CGFloat
    let onDefine: (GlossaryTerm, _ bottom: CGFloat) -> Void

    private static let numberHeight: CGFloat = 20
    private static let spacing: CGFloat = 18

    var body: some View {
        let featherSize = wheelDiameter * 0.8
        let featherTop = LessonWheel.topPadding + wheelDiameter * 0.1
        ScrollView {
            VStack(spacing: Self.spacing) {
                Text(explanation.lesson)
                    .font(.custom(Fonts.verseFontName, size: 28))
                    .fontWeight(.semibold)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, featherTop + featherSize + 6) // a long title moves the rest down
                    .frame(minHeight: max(numberY - Self.numberHeight / 2 - Self.spacing, 0), alignment: .bottom)
                number
                text
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 34)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                Image("IconNoBackground")
                    .resizable()
                    .scaledToFit()
                    .frame(width: featherSize, height: featherSize)
                    .padding(.top, featherTop)
                    .accessibilityHidden(true)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        // Text that runs on fades out above the toolbar.
        .mask {
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
            }
        }
        .padding(.bottom, 72)
        .foregroundStyle(colors.ink)
    }

    private var number: some View {
        HStack(spacing: 10) {
            Rectangle().frame(width: 44, height: 0.8).opacity(0.4)
            Text(explanation.reference)
                .font(.custom(Fonts.supportingFontName, size: 16))
                .opacity(0.75)
            Rectangle().frame(width: 44, height: 0.8).opacity(0.4)
        }
        .frame(height: Self.numberHeight)
    }

    private var text: some View {
        let texts = [explanation.body, explanation.connection].compactMap { $0 }
        let marks = Glossary.shared.marks(in: texts)
        return ForEach(texts.indices, id: \.self) { i in
            DefinableText(text: texts[i], marks: marks[i], onDefine: onDefine)
                .font(.custom(Fonts.verseFontName, size: 20))
                .lineSpacing(5)
        }
    }
}
