import SwiftUI

/// A color the reader can pick, and the feelings it offers. The reader names the feeling; the color
/// only narrows the list.
struct PaletteColor: Identifiable, Equatable {
    /// Read aloud by VoiceOver.
    let name: String
    let color: Color
    /// Keys of `FeelingLessons.color`, most common first.
    let feelings: [String]
    fileprivate let lab: SIMD3<Double>

    var id: String { name }

    fileprivate init(_ name: String, _ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ feelings: String...) {
        self.name = name
        self.color = RGB(R: r, G: g, B: b).color
        self.lab = FeelingPalette.lab(SIMD3(r, g, b) / 255)
        self.feelings = feelings
    }
}

/// Sixteen colors: light, bright and deep shades of four hues, then violet and the neutrals.
///
/// The feelings are the ones most often linked to each color across 132 studies (Jonauskaite & Mohr,
/// 2025, tables 7-10). Lightness and strength change the feeling as much as the hue does, so each
/// shade has its own list. Every color offers at least one easy and one hard feeling.
enum FeelingPalette {
    static let columns = 4

    /// The color whose feelings fit any other color (sRGB, 0-1): the one that looks closest. While a
    /// finger slides, `current` keeps its place until another is clearly closer, so nothing flickers.
    static func closest(to rgb: SIMD3<Double>, current: PaletteColor? = nil) -> PaletteColor {
        let target = lab(rgb)
        func distance(_ color: PaletteColor) -> Double {
            let d = color.lab - target
            return (d * d).sum().squareRoot() * (color == current ? 0.88 : 1)
        }
        return colors.min { distance($0) < distance($1) }!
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
        PaletteColor("Black", 20, 20, 20, "sad", "afraid", "angry", "strong"),
    ]
}
