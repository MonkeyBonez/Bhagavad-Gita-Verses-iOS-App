import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

struct FeelingPaletteTests {
    private static let feelings = Set(FeelingPalette.colors.flatMap(\.feelings))

    @Test func fillsTheGridWithFourFeelingsEach() {
        #expect(FeelingPalette.colors.count.isMultiple(of: FeelingPalette.columns))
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
        for feeling in ["sad", "afraid", "anxious", "angry", "lonely", "tired"] {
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
}
