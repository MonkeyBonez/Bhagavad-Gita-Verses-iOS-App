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
