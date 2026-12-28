import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

struct BookmarkedVersesModelTests {
    @Test func staysSortedWithoutDuplicates() {
        var model = BookmarkedVersesModel()
        for i in [30, 10, 20, 10] { model.add(globalIndex: i) }
        #expect(model.allIndices == [10, 20, 30])
    }

    @Test func removesOnlyTheGivenVerse() {
        var model = BookmarkedVersesModel()
        for i in [10, 20, 30] { model.add(globalIndex: i) }
        model.remove(globalIndex: 20)
        model.remove(globalIndex: 99)
        #expect(model.allIndices == [10, 30])
    }

    @Test func ignoresOutOfRangeBookmarks() {
        var model = BookmarkedVersesModel()
        model.add(globalIndex: 0); model.add(globalIndex: 5000)
        let marked = model.markBookmarked(allVerses: [Verse(text: "a", chapterNumber: 1, verseNumber: 1)])
        #expect(marked.count == 1 && marked[0].bookmarked)
    }
}

struct SavedLessonTests {
    private let lesson = "Act without attachment to the outcome."

    private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "SavedLessonTests.\(UUID().uuidString)", d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        try body(d)
    }

    @Test func comesBackAsItWasSaved() {
        withDefaults { d in
            #expect(SavedLesson.load(from: d).isEmpty)
            let saved = [SavedLesson(lesson: lesson, passage: UnitRange(chapter: 4, start: 19, end: 21))]
            SavedLesson.save(saved, to: d)
            #expect(SavedLesson.load(from: d) == saved && saved[0].passage.key == "4:19-21")
        }
    }

    /// It leads to a related lesson later, never to itself, and only once if its first verse is saved too.
    @Test func countsAsABookmarkForTheWeeklyLesson() throws {
        let lessons = try #require(WeeklyLessons.loadBundled()), index = try #require(LessonCatalog.index(of: lesson))
        try withDefaults { d in
            let passage = LessonCatalog.passages(at: index)[0]
            let saved = SavedLesson(lesson: lesson, passage: passage)
            SavedLesson.save([saved, SavedLesson(lesson: "No longer in the app", passage: passage)], to: d)
            d.set(try JSONSerialization.data(withJSONObject: [["index": saved.firstVerse, "ts": 5.0]]), forKey: DefaultsKeys.savedVersesV2)
            let offers = WeeklyLessonPicker.bookmarks(in: lessons, defaults: d)
            #expect(offers == [WeeklyBookmark(verse: saved.firstVerse, date: saved.ts, lessons: lessons.related[index])])
            #expect(!lessons.related[index].contains(index))
        }
    }

    @Test func sharingLeavesOutThePersonalNote() throws {
        let found = LessonExplanations.shared.lessons.first { !$0.value.main.connections.isEmpty }
        let (text, entry) = try #require(found.map { ($0.key, $0.value.main) })
        let need = try #require(entry.connections.keys.first.flatMap(GuidanceNeed.init))
        let explanation = try #require(LessonExplanation(lesson: text, passage: UnitRange(chapter: 1, start: 1, end: 1), need: need))
        let note = try #require(explanation.connection)
        #expect(explanation.shareText.contains(text) && explanation.shareText.contains(entry.explanation))
        #expect(!explanation.shareText.contains(note) && explanation.shareText.contains(DeeplinkScheme.trackedAppStoreURL))
    }
}
