import Foundation

/// A color and the feelings it offers. Every other color blends the feelings of those around it.
struct PaletteColor: Identifiable {
    /// Read aloud by VoiceOver.
    let name: String
    /// sRGB, 0-1.
    let rgb: SIMD3<Double>
    /// Keys of `FeelingLessons.color`, most common first.
    let feelings: [String]
    fileprivate let lab: SIMD3<Double>

    var id: String { name }

    fileprivate init(_ name: String, _ r: Double, _ g: Double, _ b: Double, _ feelings: String...) {
        self.name = name
        self.rgb = SIMD3(r, g, b) / 255
        self.lab = FeelingPalette.lab(SIMD3(r, g, b) / 255)
        self.feelings = feelings
    }
}

/// Sixteen colors: light, bright and deep shades of four hues, then violet and the neutrals.
///
/// The feelings are the ones most often linked to each color across 132 studies (Jonauskaite & Mohr,
/// 2025, tables 7-10). Lightness and strength change the feeling as much as the hue does, so each
/// shade has its own list. Black offers guilt over anger, which has the reds: people in
/// 37 countries linked guilt to black more than to any other color (Jonauskaite, 2024, osf.io/2w6gh). The reader names the feeling; the color only narrows the list.
enum FeelingPalette {
    static let choices = 4

    /// How far a color's feelings reach, in Oklab. Wide enough that the list changes about one feeling
    /// at a time, narrow enough that the sixteen keep their own. Compared with people's ratings of 71
    /// colors (Schloss et al., 2026), blending offers the top feeling more often than the closest color does.
    private static let reach = 0.07
    /// What a feeling counts for by its place in a color's list.
    private static let weights = [1, 0.8, 0.6, 0.45]
    private static let allFeelings = Set(colors.flatMap(\.feelings)).sorted()
    private static let easyFeelings = allFeelings.filter { GuidanceNeedSorter.need(emotion: $0) == .good }

    /// The four feelings that fit any color, always with an easy and a hard one among them. While a finger
    /// slides, those in `current` keep their place until another clearly fits better, so nothing flickers.
    static func feelings(for rgb: SIMD3<Double>, current: [String] = []) -> [String] {
        let target = lab(rgb)
        var scores: [String: Double] = [:]
        for color in colors {
            let d = color.lab - target
            let share = exp(-(d * d).sum() / (2 * reach * reach))
            for (feeling, weight) in zip(color.feelings, weights) { scores[feeling, default: 0] += share * weight }
        }
        for feeling in current { scores[feeling]? *= 1.12 }
        // Sorted by name first, so that a tie always falls the same way.
        let ranked = allFeelings.sorted { scores[$0, default: 0] > scores[$1, default: 0] }
        var best = Array(ranked.prefix(choices))
        let easy = best.filter(easyFeelings.contains).count
        if easy == 0 || easy == choices, let other = ranked.first(where: { easyFeelings.contains($0) == (easy == 0) }) {
            best[choices - 1] = other
        }
        guard current.count == choices else { return best }
        var arriving = best.filter { !current.contains($0) }.makeIterator()
        return current.map { best.contains($0) ? $0 : arriving.next() ?? $0 }
    }

    /// Oklab, where equal distances look about equally different.
    fileprivate static func lab(_ rgb: SIMD3<Double>) -> SIMD3<Double> {
        func linear(_ u: Double) -> Double { u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4) }
        let r = linear(rgb.x), g = linear(rgb.y), b = linear(rgb.z)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return SIMD3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                     1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                     0.0259040371 * l + 0.4072456426 * m - 0.8086757660 * s)
    }

    static let colors: [PaletteColor] = [
        PaletteColor("Pink", 242, 184, 198, "loving", "happy", "playful", "shy"),
        PaletteColor("Yellow", 255, 216, 77, "happy", "excited", "hopeful", "anxious"),
        PaletteColor("Pale green", 181, 201, 168, "calm", "content", "hopeful", "tired"),
        PaletteColor("Light blue", 169, 211, 240, "calm", "happy", "hopeful", "lonely"),

        PaletteColor("Red", 218, 58, 48, "angry", "loving", "excited", "anxious"),
        PaletteColor("Orange", 242, 140, 40, "happy", "playful", "excited", "frustrated"),
        PaletteColor("Green", 63, 158, 91, "calm", "content", "jealous", "hopeful"),
        PaletteColor("Blue", 47, 111, 214, "sad", "calm", "proud", "lonely"),

        PaletteColor("Dark red", 107, 26, 42, "angry", "ashamed", "guilty", "loving"),
        PaletteColor("Brown", 111, 74, 48, "disgusted", "sad", "bored", "content"),
        PaletteColor("Dark green", 28, 78, 58, "afraid", "jealous", "disgusted", "calm"),
        PaletteColor("Dark blue", 27, 42, 85, "sad", "afraid", "lonely", "calm"),

        PaletteColor("Purple", 123, 79, 201, "proud", "sad", "loving", "calm"),
        PaletteColor("White", 251, 250, 245, "calm", "happy", "hopeful", "empty"),
        PaletteColor("Gray", 142, 145, 150, "sad", "disappointed", "tired", "calm"),
        PaletteColor("Black", 20, 20, 20, "sad", "afraid", "guilty", "strong"),
    ]
}

/// The colors to slide across: white along the top, black along the bottom, red round to pink from the
/// left, and gray down the right side.
enum FeelingField {
    private static let white = SIMD3(repeating: 0.985), black = SIMD3(repeating: 0.04)
    /// Pale, bright, dark and deep, in the same soft shades as the sixteen.
    private static let rows: [[SIMD3<Double>]] = {
        let pale: [SIMD3<Double>] = [[0.98, 0.84, 0.81], [0.99, 0.89, 0.78], [1.00, 0.96, 0.79], [0.86, 0.92, 0.82], [0.81, 0.93, 0.92], [0.80, 0.90, 0.98], [0.89, 0.85, 0.97], [0.98, 0.86, 0.90]]
        let bright: [SIMD3<Double>] = [[0.85, 0.23, 0.19], [0.95, 0.55, 0.16], [0.98, 0.82, 0.27], [0.30, 0.64, 0.37], [0.15, 0.60, 0.60], [0.18, 0.44, 0.84], [0.48, 0.31, 0.79], [0.88, 0.40, 0.58]]
        let deep: [SIMD3<Double>] = [[0.27, 0.06, 0.10], [0.30, 0.17, 0.10], [0.32, 0.26, 0.08], [0.07, 0.22, 0.15], [0.04, 0.20, 0.22], [0.07, 0.11, 0.26], [0.16, 0.09, 0.30], [0.30, 0.07, 0.18]]
        return [pale, bright, zip(bright, deep).map { mix($0, $1, 0.53) }, deep]
    }()
    private static let heights = [0.02, 0.12, 0.42, 0.70, 0.88, 0.98]

    /// The color at a place in the field, 0-1 from its top left.
    static func color(_ x: Double, _ y: Double) -> SIMD3<Double> {
        let across = min(x / 0.86, 1) * Double(rows[0].count - 1), i = min(Int(across), rows[0].count - 2)
        let column = [white] + rows.map { mix($0[i], $0[i + 1], across - Double(i)) } + [black]
        let row = max(0, min((heights.firstIndex { $0 > y } ?? heights.count) - 1, heights.count - 2))
        let hue = mix(column[row], column[row + 1], share(y, heights[row], heights[row + 1]))
        return mix(hue, mix(white, black, share(y, heights[0], heights[heights.count - 1])), share(x, 0.82, 0.94))
    }

    private static func share(_ value: Double, _ from: Double, _ to: Double) -> Double { min(max((value - from) / (to - from), 0), 1) }
    private static func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ share: Double) -> SIMD3<Double> { a + (b - a) * share }
}
