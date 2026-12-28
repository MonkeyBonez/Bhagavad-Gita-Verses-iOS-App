import Foundation

/// A named color in the field, for VoiceOver.
struct PaletteColor: Identifiable {
    let name: String
    /// Its place in the field, 0-1 from the top left.
    let x: Double, y: Double

    var id: String { name }
}

/// Which feelings to offer for a color. The reader names the feeling; the color only narrows the list.
///
/// `color_feelings.json` holds how well each feeling fits each place in the field. It is made once, from
/// published studies (`utils/color_feelings/build_color_feelings.py`), and never learns from readers.
struct FeelingPalette: Decodable {
    static let choices = 4

    static let shared: FeelingPalette = {
        guard let url = Bundle.main.url(forResource: "color_feelings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let palette = try? JSONDecoder().decode(FeelingPalette.self, from: data),
              palette.size > 1, palette.scores.count > choices,
              palette.scores.values.allSatisfy({ $0.count == palette.size * palette.size }) else {
            assertionFailure("color_feelings.json is missing or unreadable")
            return FeelingPalette(size: 2, scores: ["happy": [2, 2, 2, 2], "calm": [2, 2, 1, 1], "sad": [1, 1, 2, 2], "afraid": [1, 1, 1, 1]])
        }
        return palette
    }()

    /// Places across and down that have a score; the ones between are blended.
    let size: Int
    /// Row by row from the top left. The keys are those of `FeelingLessons.color`.
    let scores: [String: [Double]]

    /// The four feelings that fit a place best, always with an easy and a hard one among them. While a finger
    /// slides, those in `current` keep their place until another clearly fits better, so nothing flickers.
    func feelings(x: Double, y: Double, current: [String] = []) -> [String] {
        let across = x * Double(size - 1), down = y * Double(size - 1)
        let column = min(Int(across), size - 2), row = min(Int(down), size - 2)
        let u = across - Double(column), v = down - Double(row), at = row * size + column
        // Sorted by name first, so that a tie always falls the same way.
        let ranked = scores.map { feeling, s in
            let score = (s[at] * (1 - u) + s[at + 1] * u) * (1 - v) + (s[at + size] * (1 - u) + s[at + size + 1] * u) * v
            return (feeling, current.contains(feeling) ? score * 1.12 : score)
        }
        .sorted { ($1.1, $0.0) < ($0.1, $1.0) }
        .map(\.0)
        var best = Array(ranked.prefix(Self.choices))
        let easy = best.filter(Self.isEasy).count
        if easy == 0 || easy == Self.choices, let other = ranked.first(where: { Self.isEasy($0) == (easy == 0) }) {
            best[Self.choices - 1] = other
        }
        guard current.count == Self.choices else { return best }
        var arriving = best.filter { !current.contains($0) }.makeIterator()
        return current.map { best.contains($0) ? $0 : arriving.next() ?? $0 }
    }

    private static func isEasy(_ feeling: String) -> Bool { GuidanceNeedSorter.need(emotion: feeling) == .good }

    static let colors = [
        PaletteColor(name: "Pink", x: 0.86, y: 0.22),
        PaletteColor(name: "Yellow", x: 0.24, y: 0.38),
        PaletteColor(name: "Pale green", x: 0.37, y: 0.23),
        PaletteColor(name: "Light blue", x: 0.58, y: 0.18),
        PaletteColor(name: "Red", x: 0.01, y: 0.43),
        PaletteColor(name: "Orange", x: 0.12, y: 0.42),
        PaletteColor(name: "Green", x: 0.37, y: 0.46),
        PaletteColor(name: "Blue", x: 0.62, y: 0.42),
        PaletteColor(name: "Dark red", x: 0.01, y: 0.78),
        PaletteColor(name: "Brown", x: 0.16, y: 0.79),
        PaletteColor(name: "Dark green", x: 0.41, y: 0.79),
        PaletteColor(name: "Dark blue", x: 0.61, y: 0.83),
        PaletteColor(name: "Purple", x: 0.73, y: 0.42),
        PaletteColor(name: "White", x: 0.22, y: 0.03),
        PaletteColor(name: "Gray", x: 0.94, y: 0.44),
        PaletteColor(name: "Black", x: 0.94, y: 0.94),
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
