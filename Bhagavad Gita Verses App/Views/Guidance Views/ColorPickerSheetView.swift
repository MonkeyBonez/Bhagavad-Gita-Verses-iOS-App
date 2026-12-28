import SwiftUI

/// Pick a color, then name the feeling. It asks about mood on purpose: the color people are drawn to
/// says little about how they feel, while the one they match to their mood does (Carruthers, 2010).
struct ColorPickerSheetView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var selected: PaletteColor?
    /// The exact color picked, which can lie between the sixteen.
    @State private var picked: SIMD3<Double>?
    @State private var route = ColorRoute.last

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
                    switch route {
                    case .sixteen: swatches
                    case .own: VStack(spacing: 22) { swatches; ownColor }
                    case .shades: ShadePicker(picked: picked, ink: foregroundColor, onPick: pick) { selected = nil; picked = nil }
                    case .field: ColorField(picked: picked, ink: foregroundColor, onPick: pick)
                    }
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
        .safeAreaInset(edge: .bottom) {
            Picker("Prototype", selection: $route) {
                ForEach(ColorRoute.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 24)
            .padding(.bottom, 4)
        }
        .onChange(of: route) { _, new in
            ColorRoute.last = new
            selected = nil
            picked = nil
        }
    }

    private func pick(_ rgb: SIMD3<Double>) {
        picked = rgb
        let match = FeelingPalette.closest(to: rgb, current: selected)
        if match != selected { withAnimation(.smooth(duration: 0.25)) { selected = match } }
    }

    private var ownColor: some View {
        ColorPicker(selection: Binding(
            get: { picked?.color ?? .white },
            set: { color in
                let c = color.resolve(in: EnvironmentValues())
                pick(SIMD3(Double(c.red), Double(c.green), Double(c.blue)))
            }
        ), supportsOpacity: false) {
            Text("Pick your own color")
        }
        .fixedSize()
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .overlay(Capsule().strokeBorder(foregroundColor.opacity(picked == nil ? 0.3 : 1), lineWidth: picked == nil ? 1 : 2))
    }

    private var swatches: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: FeelingPalette.columns), spacing: 18) {
            ForEach(FeelingPalette.colors) { swatch in
                let isSelected = swatch == selected && picked == nil
                Button {
                    withAnimation(.smooth(duration: 0.3)) { selected = swatch; picked = nil }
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
                            .background(Capsule().fill((picked?.color ?? swatch.color).opacity(colorScheme == .light ? 0.18 : 0.35)))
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

// MARK: - Prototypes, to choose one of

private enum ColorRoute: String, CaseIterable {
    case sixteen = "16", own = "16 + own", shades = "Shades", field = "Field"
    /// Kept while the app runs, so that trying one again doesn't start over.
    @MainActor static var last = ColorRoute.sixteen
}

private extension SIMD3<Double> {
    var color: Color { Color(.sRGB, red: x, green: y, blue: z) }
    func mixed(with other: SIMD3<Double>, _ share: Double) -> SIMD3<Double> { self + (other - self) * share }
}

/// A color first, then a shade of it.
private struct ShadePicker: View {
    let picked: SIMD3<Double>?
    let ink: Color
    let onPick: (SIMD3<Double>) -> Void
    let onBack: () -> Void
    @State private var family: Int?

    private static let families: [(name: String, rgb: SIMD3<Double>)] = [
        ("Pink", [0.93, 0.47, 0.62]), ("Red", [0.85, 0.23, 0.19]), ("Orange", [0.95, 0.55, 0.16]),
        ("Yellow", [0.98, 0.82, 0.25]), ("Green", [0.25, 0.62, 0.36]), ("Blue", [0.18, 0.44, 0.84]),
        ("Purple", [0.48, 0.31, 0.79]), ("Brown", [0.50, 0.34, 0.22]), ("Gray", [0.55, 0.56, 0.58]),
    ]

    private static func shades(of index: Int) -> [(name: String, rgb: SIMD3<Double>)] {
        let (name, rgb) = families[index]
        if name == "Gray" {
            return [("White", 0.98), ("Pale gray", 0.82), ("Light gray", 0.68), ("Gray", 0.52), ("Dark gray", 0.28), ("Black", 0.07)]
                .map { ($0.0, SIMD3(repeating: $0.1)) }
        }
        let white = SIMD3(1.0, 1, 1), black = SIMD3(0.03, 0.03, 0.05)
        return [("Pale", rgb.mixed(with: white, 0.72)), ("Light", rgb.mixed(with: white, 0.42)), ("", rgb),
                ("Rich", rgb.mixed(with: black, 0.25)), ("Dark", rgb.mixed(with: black, 0.5)), ("Deep", rgb.mixed(with: black, 0.72))]
            .map { ($0.0.isEmpty ? name : "\($0.0) \(name.lowercased())", $0.1) }
    }

    var body: some View {
        let circles = family.map(Self.shades) ?? Self.families
        VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 26), count: 3), spacing: 20) {
                ForEach(circles.indices, id: \.self) { i in
                    let isSelected = family != nil && circles[i].rgb == picked
                    Button {
                        if family == nil {
                            withAnimation(.smooth(duration: 0.35)) { family = i }
                        } else {
                            onPick(circles[i].rgb)
                        }
                    } label: {
                        Circle()
                            .fill(circles[i].rgb.color)
                            .overlay(Circle().strokeBorder(ink.opacity(0.4), lineWidth: 1))
                            .padding(isSelected ? 8 : 3)
                            .overlay(Circle().strokeBorder(ink, lineWidth: 2).opacity(isSelected ? 1 : 0))
                            .aspectRatio(1, contentMode: .fit)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(circles[i].name)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .id(family)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
            if family != nil {
                Button {
                    withAnimation(.smooth(duration: 0.35)) { family = nil; onBack() }
                } label: {
                    Label("All colors", systemImage: "chevron.left")
                        .font(.subheadline)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Every color at once, to slide across: light at the top, deep at the bottom, grays underneath.
private struct ColorField: View {
    let picked: SIMD3<Double>?
    let ink: Color
    let onPick: (SIMD3<Double>) -> Void
    /// Where the finger is, as a share of the field or of the strip.
    @State private var spot: (isGray: Bool, at: CGPoint)?

    var body: some View {
        VStack(spacing: 16) {
            area(isGray: false).frame(height: 300)
            area(isGray: true).frame(height: 44)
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
            ForEach(FeelingPalette.colors) { swatch in
                let c = swatch.color.resolve(in: EnvironmentValues())
                Button(swatch.name) { onPick(SIMD3(Double(c.red), Double(c.green), Double(c.blue))) }
            }
        }
    }

    private func area(isGray: Bool) -> some View {
        GeometryReader { geo in
            Image(decorative: isGray ? Self.grayImage : Self.image, scale: 1)
                .resizable()
                .interpolation(.high)
                .clipShape(RoundedRectangle(cornerRadius: isGray ? 22 : 28))
                .overlay(RoundedRectangle(cornerRadius: isGray ? 22 : 28).strokeBorder(ink.opacity(0.25), lineWidth: 1))
                .overlay {
                    if let spot, spot.isGray == isGray, let picked {
                        Circle()
                            .fill(picked.color)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                            .frame(width: 54, height: 54)
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                            .position(x: spot.at.x * geo.size.width, y: spot.at.y * geo.size.height)
                    }
                }
                .contentShape(Rectangle())
                .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    let x = min(max(drag.location.x / geo.size.width, 0), 1)
                    let y = isGray ? 0.5 : min(max(drag.location.y / geo.size.height, 0), 1)
                    spot = (isGray, CGPoint(x: x, y: y))
                    onPick(isGray ? Self.gray(x) : Self.color(x, y))
                })
        }
    }

    static func gray(_ x: Double) -> SIMD3<Double> { SIMD3(repeating: 0.98 - 0.92 * x) }

    /// Light, bright and deep, from red on the left round to pink, in the same soft shades as the sixteen.
    private static let rows: [[SIMD3<Double>]] = [
        [[0.98, 0.84, 0.81], [0.99, 0.89, 0.78], [1.00, 0.96, 0.79], [0.86, 0.92, 0.82], [0.81, 0.93, 0.92], [0.80, 0.90, 0.98], [0.89, 0.85, 0.97], [0.98, 0.86, 0.90]],
        [[0.85, 0.23, 0.19], [0.95, 0.55, 0.16], [0.98, 0.82, 0.27], [0.30, 0.64, 0.37], [0.15, 0.60, 0.60], [0.18, 0.44, 0.84], [0.48, 0.31, 0.79], [0.88, 0.40, 0.58]],
        [[0.27, 0.06, 0.10], [0.30, 0.17, 0.10], [0.32, 0.26, 0.08], [0.07, 0.22, 0.15], [0.04, 0.20, 0.22], [0.07, 0.11, 0.26], [0.16, 0.09, 0.30], [0.30, 0.07, 0.18]],
    ]

    static func color(_ x: Double, _ y: Double) -> SIMD3<Double> {
        func along(_ row: [SIMD3<Double>]) -> SIMD3<Double> {
            let at = x * Double(row.count - 1), i = min(Int(at), row.count - 2)
            return row[i].mixed(with: row[i + 1], at - Double(i))
        }
        return y < 0.5 ? along(rows[0]).mixed(with: along(rows[1]), y / 0.5) : along(rows[1]).mixed(with: along(rows[2]), (y - 0.5) / 0.5)
    }

    private static let image = render(96, 64, color)
    private static let grayImage = render(96, 1) { x, _ in gray(x) }

    private static func render(_ width: Int, _ height: Int, _ color: (Double, Double) -> SIMD3<Double>) -> CGImage {
        var bytes: [UInt8] = []
        for row in 0..<height {
            for column in 0..<width {
                let c = color((Double(column) + 0.5) / Double(width), (Double(row) + 0.5) / Double(height))
                bytes += [c.x, c.y, c.z, 1].map { UInt8(min(max($0, 0), 1) * 255) }
            }
        }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }
}

#Preview("Color Picker") {
    ColorPickerSheetView(onClose: {}, onSubmit: { _ in }, onSomethingElse: {})
}
