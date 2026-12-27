import SwiftUI

/// The prewritten explanation of a lesson, shown when the reader finishes it or asks for it.
/// In the guidance flow it opens with how the lesson meets what they came for.
struct VerseExplanationSheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var definition: GlossaryTerm?

    let explanation: LessonExplanation
    let isBookmarked: Bool

    private var colors: PageColors { PageColors(colorScheme, isBookmarked: isBookmarked) }

    var body: some View {
        let texts = [explanation.connection, explanation.body].compactMap { $0 }
        let marks = Glossary.shared.marks(in: texts)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(explanation.reference)
                    .font(.custom(Fonts.supportingFontName, size: 16))
                    .opacity(0.7)
                Text(explanation.lesson)
                    .font(.custom(Fonts.verseFontName, size: 28))
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(texts.indices, id: \.self) { i in
                    DefinableText(text: texts[i], marks: marks[i]) { term in
                        withAnimation(.easeOut(duration: 0.2)) { definition = term }
                    }
                    .font(.custom(Fonts.verseFontName, size: 20))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 34)
            .padding(.bottom, 24)
        }
        .foregroundStyle(colors.ink)
        .safeAreaInset(edge: .bottom) {
            if let definition {
                DefinitionCard(term: definition, isBookmarked: isBookmarked) {
                    withAnimation(.easeOut(duration: 0.2)) { self.definition = nil }
                }
                .padding(16)
            }
        }
        .presentationBackground(colors.paper)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
