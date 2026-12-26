import Foundation

struct VersesReader {
    let versesFilePath = Bundle.main.path(forResource: "verses-formatted", ofType: "json")
    let weeklyLessonIndex = LessonUnitsIndex()
    var chapterNumber: Int = 0
    var verseNumber: Int = 0
    var verses: [Verse]
    var currentVerse: Verse
    var bookmarkedVersesModel: BookmarkedVersesModel = BookmarkedVersesModel()

    init(currentVerse: Verse = Verse(text: "", chapterNumber: 0, verseNumber: 0)) {
        self.currentVerse = currentVerse
        verses = []
        guard let verses = FileReader.getVerses(filePath: versesFilePath) else {
            return
        }
        (chapterNumber, verseNumber) = getChapterAndVerseNumber(for: Date())
        self.bookmarkedVersesModel = .loadSaved()
        self.verses = bookmarkedVersesModel.markBookmarked(allVerses: verses)
        self.currentVerse = self.verses[currentGlobalIndex]
    }

    var hasBookmarks: Bool {
        !bookmarkedVersesModel.isEmpty
    }

    var totalVerseCount: Int {
        verses.count
    }

    var currentGlobalIndex: Int {
        VersesInfo.getIndexOfVerse(chapter: chapterNumber, verse: verseNumber)
    }

    var bookmarkedGlobalIndices: [Int] {
        bookmarkedVersesModel.allIndices
    }

    mutating func setCurrentByGlobalIndex(_ index: Int) {
        guard verses.indices.contains(index) else { return }
        (chapterNumber, verseNumber) = VersesInfo.getVerseFromIndex(idx: index)
        currentVerse = verses[index]
    }

    mutating func setCurrentByChapterVerse(_ chapter: Int, _ verse: Int) {
        guard chapter > 0, chapter <= VersesInfo.versesPerChapter.count else { return }
        guard verse > 0, verse <= VersesInfo.versesPerChapter[chapter - 1] else { return }
        setCurrentByGlobalIndex(VersesInfo.getIndexOfVerse(chapter: chapter, verse: verse))
    }

    func verse(atGlobalIndex index: Int) -> Verse {
        verses[max(0, min(index, verses.count - 1))]
    }

    private func getChapterAndVerseNumber(for date: Date) -> (Int, Int) {
        // Fallback weekly selection using lesson_units.json
        guard let idx = weeklyLessonIndex, idx.count > 0 else { return (1, 1) }
        let cal = Calendar.current
        // Locale-specific week numbering
        let week = cal.component(.weekOfYear, from: date)
        let lessonIndex = max(0, (week - 1) % idx.count)
        let units = idx.units(forEmbeddingIndex: lessonIndex)
        guard let first = units.first else { return (1, 1) }
        return (first.chapter, first.start)
    }

    mutating func bookmarkCurrentVerse() {
        verses[currentGlobalIndex].bookmarked = true
        bookmarkedVersesModel.add(globalIndex: currentGlobalIndex)
        currentVerse.bookmarked = true
    }

    mutating func unbookmarkCurrentVerse() {
        verses[currentGlobalIndex].bookmarked = false
        bookmarkedVersesModel.remove(globalIndex: currentGlobalIndex)
        currentVerse.bookmarked = false
    }
}
