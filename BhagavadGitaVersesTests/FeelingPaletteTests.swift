import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

struct FeelingPaletteTests {
    private static let feelings = Set(FeelingPalette.colors.flatMap(\.feelings))

    @Test func everyColorHasFourFeelings() {
        #expect(Set(FeelingPalette.colors.map(\.name)).count == FeelingPalette.colors.count)
        for color in FeelingPalette.colors {
            #expect(Set(color.feelings).count == 4 && color.feelings.count == 4, "\(color.name)")
        }
    }

    @Test func everyColorOffersAnEasyAndAHardFeeling() {
        for color in FeelingPalette.colors {
            let good = color.feelings.filter { GuidanceNeedSorter.need(emotion: $0) == .good }.count
            #expect((1...3).contains(good), "\(color.name)")
        }
    }

    /// The formula this replaced offered sadness for 0.2% of colors, fear for 0.1% and anxiety for none.
    @Test func commonHardFeelingsAreEasyToReach() {
        for feeling in ["sad", "afraid", "anxious", "angry", "lonely", "tired", "guilty"] {
            #expect(FeelingPalette.colors.filter { $0.feelings.contains(feeling) }.count >= 2, "\(feeling)")
        }
    }

    /// Every feeling leads to lessons picked for it, each with a note for the matching need.
    @MainActor @Test func everyFeelingHasLessonsWithANoteForIt() throws {
        #expect(Set(FeelingLessons.shared.color.keys) == Self.feelings)
        for feeling in Self.feelings {
            let need = try #require(GuidanceNeedSorter.need(emotion: feeling), "\(feeling)")
            let noted = Set(GuidanceSearch.notes(for: need).map(\.match.lessonIndex))
            let lessons = FeelingLessons.shared.lessons(for: .color(feeling))
            #expect(lessons.count >= 2 && lessons.allSatisfy(noted.contains), "\(feeling): \(lessons.filter { !noted.contains($0) })")
        }
    }

    private static let field = stride(from: 0.0, through: 1, by: 0.02).flatMap { y in
        stride(from: 0.0, through: 1, by: 0.02).map { FeelingField.color($0, y) }
    }

    /// Blending must not wash out what the studies say about the sixteen themselves.
    @Test func theSixteenKeepTheirOwnFeelings() {
        for color in FeelingPalette.colors {
            #expect(Set(FeelingPalette.feelings(for: color.rgb)) == Set(color.feelings), "\(color.name)")
        }
    }

    @Test func everyPlaceInTheFieldOffersAnEasyAndAHardFeeling() {
        var reached = Set<String>()
        for rgb in Self.field {
            let feelings = FeelingPalette.feelings(for: rgb)
            let good = feelings.filter { GuidanceNeedSorter.need(emotion: $0) == .good }.count
            #expect(Set(feelings).count == 4 && (1...3).contains(good), "\(rgb): \(feelings)")
            reached.formUnion(feelings)
        }
        #expect(reached == Self.feelings, "never offered: \(Self.feelings.subtracting(reached))")
    }

    /// Sliding changes the list a little at a time, and what stays doesn't move.
    @Test func feelingsKeepTheirPlaceWhileSliding() {
        for y in stride(from: 0.05, through: 0.95, by: 0.1) {
            var current: [String] = []
            for x in stride(from: 0.0, through: 1, by: 0.005) {
                let next = FeelingPalette.feelings(for: FeelingField.color(x, y), current: current)
                if !current.isEmpty {
                    #expect(Set(next).subtracting(current).count <= 2, "\(x), \(y): \(current) to \(next)")
                    for (place, feeling) in current.enumerated() where next.contains(feeling) { #expect(next[place] == feeling) }
                }
                current = next
            }
        }
    }

    @Test func whiteIsAlongTheTopBlackAlongTheBottomAndGrayOnTheRight() {
        for x in stride(from: 0.0, through: 1, by: 0.1) {
            #expect(FeelingField.color(x, 0).min() > 0.97 && FeelingField.color(x, 1).max() < 0.05)
        }
        let gray = FeelingField.color(1, 0.5)
        #expect(gray.max() - gray.min() < 0.001 && (0.4...0.6).contains(gray.x))
    }
}
