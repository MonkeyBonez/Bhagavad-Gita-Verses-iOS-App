import SwiftUI

/// Pick a color, then name the feeling. It asks about mood on purpose: the color people are drawn to
/// says little about how they feel, while the one they match to their mood does (Carruthers, 2010).
struct ColorPickerSheetView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var picked: SIMD3<Double>?
    @State private var feelings: [String] = []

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
            VStack(spacing: 28) {
                Text("Which color is closest\nto how you feel?")
                    .font(.system(.title2, design: .serif))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                ColorField(picked: picked, ink: foregroundColor, onPick: pick)
                    .frame(minHeight: 200, maxHeight: 420)
                // Holds its space, so the field stays put when the feelings appear.
                choices.opacity(picked == nil ? 0 : 1).disabled(picked == nil).accessibilityHidden(picked == nil)
            }
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: 420)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onClose) { Image(systemName: "xmark") }
                        .tint(foregroundColor)
                        .accessibilityLabel("Close")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: feelings)
    }

    private func pick(x: Double, y: Double) {
        let rgb = FeelingField.color(x, y)
        withAnimation(.smooth(duration: 0.25)) {
            if picked == nil { picked = rgb }
            feelings = FeelingPalette.shared.feelings(x: x, y: y, current: feelings)
        }
        picked = rgb // the color itself follows the finger exactly
    }

    private var choices: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(0..<FeelingPalette.choices, id: \.self) { place in
                    let feeling = feelings.indices.contains(place) ? feelings[place] : ""
                    Button { onSubmit(.color(feeling)) } label: {
                        Text(feeling.capitalized)
                            .font(.body.weight(.medium))
                            .id(feeling)
                            .transition(.opacity)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Capsule().fill((picked?.color ?? .clear).opacity(colorScheme == .light ? 0.18 : 0.35)))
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

private extension SIMD3<Double> {
    var color: Color { Color(.sRGB, red: x, green: y, blue: z) }
}

/// Every color at once, to slide across.
private struct ColorField: View {
    let picked: SIMD3<Double>?
    let ink: Color
    let onPick: (_ x: Double, _ y: Double) -> Void
    /// Where the finger is, as a share of the field.
    @State private var spot: UnitPoint?

    private static let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    var body: some View {
        GeometryReader { geo in
            Image(decorative: Self.image, scale: 1)
                .resizable()
                .interpolation(.high)
                .clipShape(Self.shape)
                .overlay(Self.shape.strokeBorder(ink.opacity(0.25), lineWidth: 1))
                .overlay {
                    if let spot, let picked {
                        Circle()
                            .fill(picked.color)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                            .frame(width: 54, height: 54)
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                            .position(x: spot.x * geo.size.width, y: spot.y * geo.size.height)
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    let at = UnitPoint(x: min(max(drag.location.x / geo.size.width, 0), 1), y: min(max(drag.location.y / geo.size.height, 0), 1))
                    spot = at
                    onPick(at.x, at.y)
                })
        }
        .overlay {
            Text("Slide until it feels right")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial, in: Capsule())
                .opacity(picked == nil ? 1 : 0)
                .allowsHitTesting(false)
        }
        // Sliding across colors is no use without seeing them, so VoiceOver gets the sixteen by name.
        .accessibilityRepresentation {
            ForEach(FeelingPalette.colors) { color in
                Button(color.name) { spot = nil; onPick(color.x, color.y) }
            }
        }
    }

    private static let image: CGImage = {
        let width = 120, height = 120
        var bytes: [UInt8] = []
        for row in 0..<height {
            for column in 0..<width {
                let c = FeelingField.color((Double(column) + 0.5) / Double(width), (Double(row) + 0.5) / Double(height))
                bytes += [c.x, c.y, c.z, 1].map { UInt8(min(max($0, 0), 1) * 255) }
            }
        }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }()
}

#Preview("Color Picker") {
    ColorPickerSheetView(onClose: {}, onSubmit: { _ in }, onSomethingElse: {})
}
