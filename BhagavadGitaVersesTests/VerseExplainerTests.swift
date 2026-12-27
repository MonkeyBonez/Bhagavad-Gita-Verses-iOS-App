import Testing
import Foundation
@testable import Bhagavad_Gita_Verses

struct VerseExplainerTests {
    @Test func verseLessonMapResolvesKnownVerse() {
        let lesson = VerseLessonMap.lesson(chapter: 2, verse: 47)
        #expect(lesson?.isEmpty == false)
    }

    @Test func verseLessonMapResolvesContextAndWhyForKnownVerse() {
        #expect(VerseLessonMap.lessonWhy(chapter: 2, verse: 47)?.isEmpty == false)
        #expect(VerseLessonMap.lessonContext(chapter: 2, verse: 47)?.isEmpty == false)
    }

    @Test func lessonContextIndexAlignsWithLessonTexts() throws {
        let contexts = try #require(LessonContextIndex())
        let texts = try #require(LessonTextsIndex())
        #expect(contexts.count == texts.count)
    }

    @Test func indexAccessorsReturnNilOutOfRange() throws {
        let texts = try #require(LessonTextsIndex())
        #expect(texts.text(forIndex: 10_000) == nil)
        #expect(texts.text(forIndex: -1) == nil)
        let contexts = try #require(LessonContextIndex())
        #expect(contexts.why(forIndex: 10_000) == nil)
        #expect(contexts.context(forIndex: -1) == nil)
    }
}
