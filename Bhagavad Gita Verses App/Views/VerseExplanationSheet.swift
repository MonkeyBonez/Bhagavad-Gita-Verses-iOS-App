import SwiftUI

/// The prewritten explanation of a lesson. In the guidance flow it opens with how the lesson meets
/// what the reader came for.
struct ExplanationText: View {
    let explanation: LessonExplanation
    let onDefine: (GlossaryTerm) -> Void

    var body: some View {
        let texts = [explanation.connection, explanation.body].compactMap { $0 }
        let marks = Glossary.shared.marks(in: texts)
        VStack(alignment: .leading, spacing: 18) {
            Text(explanation.reference)
                .font(.custom(Fonts.supportingFontName, size: 16))
                .opacity(0.7)
            Text(explanation.lesson)
                .font(.custom(Fonts.verseFontName, size: 28))
                .fontWeight(.semibold)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(texts.indices, id: \.self) { i in
                DefinableText(text: texts[i], marks: marks[i], onDefine: onDefine)
                    .font(.custom(Fonts.verseFontName, size: 20))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The explanation as a page of the book, below the wheel.
struct ExplanationPage: View {
    let explanation: LessonExplanation
    let colors: PageColors
    /// Kept free for the wheel above and the toolbar below.
    let top: CGFloat
    let bottom: CGFloat
    let onDefine: (GlossaryTerm) -> Void

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                ExplanationText(explanation: explanation, onDefine: onDefine)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                    .frame(minHeight: max(geo.size.height - top - bottom, 0)) // centered when it is short
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .padding(.top, top)
            .padding(.bottom, bottom)
        }
        .foregroundStyle(colors.ink)
    }
}

/// The explanation as a sheet. The page it is on places it, so that it rises with the swipe.
struct ExplanationSheet: View {
    static let handleHeight: CGFloat = 34

    let explanation: LessonExplanation
    let colors: PageColors
    let maxHeight: CGFloat
    /// Paper drawn past the bottom safe area.
    let bottomInset: CGFloat
    @Binding var height: CGFloat
    let onDefine: (GlossaryTerm) -> Void
    let onClose: () -> Void
    @State private var pull: CGFloat = 0
    /// Where the sheet's top edge is on screen.
    @State private var topEdge: CGFloat = 0

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
        VStack(spacing: 0) {
            // The page hears every tap, so it also handles one here (`VerseView.turnPage`).
            Capsule()
                .frame(width: 38, height: 5)
                .opacity(0.35)
                .frame(maxWidth: .infinity, minHeight: Self.handleHeight)
                .accessibilityElement()
                .accessibilityLabel("Close explanation")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, onClose)
            ScrollView {
                ExplanationText(explanation: explanation, onDefine: onDefine)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = min($0 + Self.handleHeight, maxHeight) }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .frame(height: height > 0 ? height : maxHeight)
        .background {
            shape.fill(colors.paper)
                .overlay(shape.strokeBorder(colors.ink.opacity(0.2), lineWidth: 1))
                .padding(.bottom, -bottomInset)
                .shadow(color: .black.opacity(0.18), radius: 16, y: -2)
        }
        .foregroundStyle(colors.ink)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { topEdge = $0 }
        .offset(y: pull)
        .simultaneousGesture(
            // Measured on the screen, because the sheet itself moves with the finger.
            DragGesture(minimumDistance: 12, coordinateSpace: .global)
                .onChanged { drag in
                    guard drag.startLocation.y < topEdge + 80, drag.translation.height > abs(drag.translation.width) else { return }
                    pull = drag.translation.height
                }
                .onEnded { _ in
                    if pull > 70 { onClose() }
                    withAnimation(.smooth(duration: 0.3)) { pull = 0 }
                }
        )
    }
}

/// Fades the toolbar out from under the rising sheet. Its own view, so that a swipe doesn't redraw the page.
struct HiddenUnderSheet: ViewModifier {
    let wheel: LessonWheel
    /// Where in the pager the sheet is fully up; nil when there is no sheet.
    let sheetPosition: Double?

    func body(content: Content) -> some View {
        let risen = sheetPosition.map { max(0, 1 - abs(wheel.position - $0)) } ?? 0
        content
            .opacity(1 - min(risen * 3, 1))
            .allowsHitTesting(risen < 0.3)
    }
}
