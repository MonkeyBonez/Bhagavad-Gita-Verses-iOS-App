import SwiftUI

/// Pick a color, then name the feeling. It asks about mood on purpose: the color people are drawn to
/// says little about how they feel, while the one they match to their mood does (Carruthers, 2010).
struct ColorPickerSheetView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var selected: PaletteColor?

    let onClose: () -> Void
    let onSubmit: (GuidanceRequest) -> Void
    /// The reader's feeling isn't listed, so they want the emotion wheel.
    let onSomethingElse: () -> Void

    private var background: some View {
        colorScheme == .light ? AppColors.parchment.linearGradient : AppColors.peacockBackground
    }

    private var foregroundColor: Color {
        colorScheme == .light ? AppColors.lightPeacock : AppColors.parchment
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 36) {
                    Text("Which color is closest\nto how you feel?")
                        .font(.system(.title2, design: .serif))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    swatches
                    // Holds its space, so the colors stay put when the feelings appear.
                    ZStack(alignment: .top) {
                        feelings(for: selected ?? FeelingPalette.colors[0])
                            .hidden()
                        if let selected {
                            feelings(for: selected)
                                .id(selected.id)
                                .transition(.opacity)
                        }
                    }
                }
                .foregroundStyle(foregroundColor)
                .frame(maxWidth: 420)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onClose) { Image(systemName: "xmark") }
                        .tint(foregroundColor)
                        .accessibilityLabel("Close")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private var swatches: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: FeelingPalette.columns), spacing: 18) {
            ForEach(FeelingPalette.colors) { swatch in
                let isSelected = swatch == selected
                Button {
                    withAnimation(.smooth(duration: 0.3)) { selected = swatch }
                } label: {
                    Circle()
                        .fill(swatch.color)
                        .overlay(Circle().strokeBorder(foregroundColor.opacity(0.4), lineWidth: 1))
                        .padding(isSelected ? 7 : 3)
                        .overlay(Circle().strokeBorder(foregroundColor, lineWidth: 2).opacity(isSelected ? 1 : 0))
                        .aspectRatio(1, contentMode: .fit)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(swatch.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private func feelings(for swatch: PaletteColor) -> some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(swatch.feelings, id: \.self) { feeling in
                    Button { onSubmit(.color(feeling)) } label: {
                        Text(feeling.capitalized)
                            .font(.body.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Capsule().fill(swatch.color.opacity(colorScheme == .light ? 0.18 : 0.35)))
                            .overlay(Capsule().strokeBorder(foregroundColor.opacity(0.45), lineWidth: 1))
                            .contentShape(Capsule())
                    }
                }
            }
            Button(action: onSomethingElse) {
                Text("Something else")
                    .font(.subheadline)
                    .underline()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityHint("Opens the emotion wheel")
        }
        .buttonStyle(.plain)
    }
}

#Preview("Color Picker") {
    ColorPickerSheetView(onClose: {}, onSubmit: { _ in }, onSomethingElse: {})
}
