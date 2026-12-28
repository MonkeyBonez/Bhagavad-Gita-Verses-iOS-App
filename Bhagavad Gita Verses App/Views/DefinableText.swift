import SwiftUI

/// Text whose glossary words have a dotted underline and open their definition when tapped.
///
/// The words are tap targets laid over the text rather than links: the verse pager listens for
/// taps on the whole page, and a link inside it never receives its own.
struct DefinableText: View {
    let text: String
    let marks: [GlossaryMark]
    /// Also given how far down the screen the word ends.
    let onDefine: (GlossaryTerm, _ bottom: CGFloat) -> Void

    private struct TermAttribute: TextAttribute { let id: String }
    private struct Word: Identifiable { let id: Int; let term: GlossaryTerm; let label: String; let rect: CGRect; let baseline: CGFloat }

    var body: some View {
        composed.overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            GeometryReader { geo in
                ForEach(words(in: layouts, geo)) { word in
                    let define = { onDefine(word.term.shown(for: word.label), geo.frame(in: .global).minY + word.rect.maxY) }
                    DottedLine()
                        .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.01, 4.5]))
                        .frame(width: word.rect.width, height: 2)
                        .position(x: word.rect.midX, y: word.baseline + 5)
                        .opacity(0.75)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    Color.clear
                        .contentShape(Rectangle())
                        .frame(width: word.rect.width + 12, height: max(word.rect.height, 40))
                        .position(x: word.rect.midX, y: word.rect.midY)
                        .onTapGesture(perform: define)
                        .accessibilityElement()
                        .accessibilityLabel(word.label)
                        .accessibilityHint("Shows what it means")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction(.default, define)
                }
            }
        }
    }

    private var composed: Text {
        var result = Text(verbatim: "")
        var position = text.startIndex
        for mark in marks {
            result = result + Text(verbatim: String(text[position..<mark.range.lowerBound]))
                + Text(verbatim: String(text[mark.range])).customAttribute(TermAttribute(id: mark.term.id))
            position = mark.range.upperBound
        }
        return result + Text(verbatim: String(text[position...]))
    }

    /// Where each marked word was laid out; a phrase broken over two lines gives two.
    private func words(in layouts: Text.LayoutKey.Value, _ geo: GeometryProxy) -> [Word] {
        var result: [Word] = []
        for anchored in layouts {
            let origin = geo[anchored.origin]
            for run in anchored.layout.flatMap({ $0 }) {
                guard let id = run[TermAttribute.self]?.id,
                      let mark = marks.first(where: { $0.term.id == id }) else { continue }
                let bounds = run.typographicBounds
                result.append(Word(id: result.count, term: mark.term, label: String(text[mark.range]),
                                   rect: bounds.rect.offsetBy(dx: origin.x, dy: origin.y),
                                   baseline: bounds.origin.y + origin.y))
            }
        }
        return result
    }

    private struct DottedLine: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: rect.minX + 1, y: rect.midY))
                p.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.midY))
            }
        }
    }
}

/// The page's own colors, which change when its verse is bookmarked.
struct PageColors {
    let ink: Color
    let paper: LinearGradient
    /// Solid stand-in for the paper, for text on an ink-colored background.
    let paperColor: Color

    init(_ scheme: ColorScheme, isBookmarked: Bool) {
        let tint = isBookmarked ? AppColors.lavender : AppColors.parchment
        ink = scheme == .light ? AppColors.lightPeacock : tint
        paper = scheme == .light ? tint.linearGradient : AppColors.peacockBackground
        paperColor = scheme == .light ? tint : AppColors.greenPeacock
    }
}

/// The one-line definition, shown over the lesson rather than in place of it.
struct DefinitionCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let term: GlossaryTerm
    let isBookmarked: Bool
    var edge = Edge.bottom
    let onClose: () -> Void

    var body: some View {
        let colors = PageColors(colorScheme, isBookmarked: isBookmarked)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: onClose) {
            VStack(alignment: .leading, spacing: 6) {
                Text(term.title)
                    .font(.custom(Fonts.verseFontName, size: 22))
                    .bold()
                Text(term.definition)
                    .font(.custom(Fonts.supportingFontName, size: 17))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .foregroundStyle(colors.ink)
            .background(colors.paper, in: shape)
            .overlay(shape.strokeBorder(colors.ink.opacity(0.25), lineWidth: 1))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Closes the definition")
        .transition(.move(edge: edge).combined(with: .opacity))
    }
}

/// Shown once, the first time a lesson with a tappable word is on screen.
struct DefinitionHint: View {
    @Environment(\.colorScheme) private var colorScheme
    let isBookmarked: Bool
    let onClose: () -> Void

    var body: some View {
        let colors = PageColors(colorScheme, isBookmarked: isBookmarked)
        Button(action: onClose) {
            Text("Tap dotted words for their meaning")
                .font(.custom(Fonts.supportingFontName, size: 16))
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .foregroundStyle(colors.paperColor)
                .background(colors.ink, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Closes this tip")
        .transition(.opacity)
    }
}
