import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

struct FeelingPaletteTests {
    private static let feelings = Set(FeelingPalette.shared.scores.keys)

    /// Fifty by fifty places across the field, each with what it offers.
    private static let offers = stride(from: 0.0, through: 1, by: 0.02).flatMap { y in
        stride(from: 0.0, through: 1, by: 0.02).map { FeelingPalette.shared.feelings(x: $0, y: y) }
    }

    @Test func everyFeelingIsEasyToReach() {
        for feeling in Self.feelings {
            let share = Double(Self.offers.filter { $0.contains(feeling) }.count) / Double(Self.offers.count)
            #expect((0.05...0.65).contains(share), "\(feeling): \(share)")
        }
    }

    /// The links people agree on most, across every study used.
    @Test func namedColorsOfferTheirBestKnownFeelings() throws {
        #expect(Set(FeelingPalette.colors.map(\.name)).count == 16)
        for (name, feeling) in [("Red", "angry"), ("Pink", "loving"), ("Yellow", "happy"), ("Light blue", "calm"), ("Gray", "sad"),
                                ("Black", "sad"), ("Black", "guilty"), ("Dark red", "guilty"), ("Brown", "disgusted"), ("White", "calm")] {
            let color = try #require(FeelingPalette.colors.first { $0.name == name })
            #expect(FeelingPalette.shared.feelings(x: color.x, y: color.y).contains(feeling), "\(name): \(feeling)")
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

    @Test func everyPlaceOffersAnEasyAndAHardFeeling() {
        for feelings in Self.offers {
            let good = feelings.filter { GuidanceNeedSorter.need(emotion: $0) == .good }.count
            #expect(Set(feelings).count == 4 && (1...3).contains(good), "\(feelings)")
        }
    }

    /// Sliding changes the list a little at a time, and what stays doesn't move.
    @Test func feelingsKeepTheirPlaceWhileSliding() {
        for y in stride(from: 0.05, through: 0.95, by: 0.1) {
            var current: [String] = []
            for x in stride(from: 0.0, through: 1, by: 0.005) {
                let next = FeelingPalette.shared.feelings(x: x, y: y, current: current)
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
