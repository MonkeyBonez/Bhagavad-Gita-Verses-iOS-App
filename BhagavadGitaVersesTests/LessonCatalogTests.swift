import Testing
@testable import Bhagavad_Gita_Verses

struct LessonCatalogTests {
    @Test func accessorsReturnNothingOutOfRange() {
        #expect(LessonCatalog.count > 0)
        for index in [-1, 10_000] {
            #expect(LessonCatalog.lesson(at: index) == nil && LessonCatalog.passages(at: index).isEmpty)
        }
    }

    /// The weekly verse opens on a lesson's first passage, so that one has to read well by itself.
    @Test func sharedOutcomeLessonOpensOnChapterEighteen() throws {
        let index = try #require((0..<LessonCatalog.count).first {
            LessonCatalog.lesson(at: $0) == "Do your part; the outcome is never yours alone to carry."
        })
        #expect(LessonCatalog.passages(at: index).map(\.key) == ["18:13-15", "11:32-34"])
    }
}
