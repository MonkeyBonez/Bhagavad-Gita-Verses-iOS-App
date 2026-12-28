import SwiftUI

/// A color the reader can pick, and the feelings it offers. The reader names the feeling; the color
/// only narrows the list.
struct PaletteColor: Identifiable, Equatable {
    /// Read aloud by VoiceOver.
    let name: String
    let color: Color
    /// Keys of `FeelingLessons.color`, most common first.
    let feelings: [String]

    var id: String { name }

    fileprivate init(_ name: String, _ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ feelings: String...) {
        self.name = name
        self.color = RGB(R: r, G: g, B: b).color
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
