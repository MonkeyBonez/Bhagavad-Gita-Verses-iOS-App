import Foundation
import SwiftUI

@Observable class QuoteModel {
    private var versesReader: VersesReader
    private let weeklyHeuristic: SattvicWeeklyHeuristic = {
        let url = Bundle.main.url(forResource: "verse_to_lesson", withExtension: "json")
        return SattvicWeeklyHeuristic(verseToLessonJSON: url)
    }()
    private var lastBackgroundedTime: Date?
    private let backgroundTimeRefreshThresholdHours: Double = 1

    var viewBookmarkAddIndicator: Bool = false
    // Increment this token to signal views to run an intro animation
    var animateFromEndToken: Int = 0
    /// The verse on screen was opened as the weekly one, so it is read as a lesson.
    private(set) var isWeeklyVerse = false
    /// Debug builds keep showing the weekly verse after it is finished, so it can be tried repeatedly.
    private static let repeatsFinishedWeeklyVerse: Bool = {
        #if DEBUG
        true
        #else
        false
        #endif
    }()

    var quote: Verse {
        versesReader.currentVerse
    }
    
    // MARK: - Paging helpers
    var totalVerseCount: Int {
        versesReader.totalVerseCount
    }

    var currentGlobalIndex: Int {
        versesReader.currentGlobalIndex
    }

    var bookmarkedGlobalIndices: [Int] {
        versesReader.bookmarkedGlobalIndices
    }

    func setCurrentByGlobalIndex(_ index: Int) {
        versesReader.setCurrentByGlobalIndex(index)
    }

    func verse(atGlobalIndex index: Int) -> Verse {
        versesReader.verse(atGlobalIndex: index)
    }

    private var chapter: Int {
        versesReader.currentVerse.chapterNumber
    }

    private var verse: Int {
        versesReader.currentVerse.verseNumber
    }

    var author: String {
        VersesInfo.author
    }

    var bookmarked: Bool {
        versesReader.currentVerse.bookmarked
    }

    init() {
        self.versesReader = VersesReader()
        if !Self.repeatsFinishedWeeklyVerse, let verse = WeeklyLessonCompletion.resumeVerse(verseCount: versesReader.totalVerseCount) {
            versesReader.setCurrentByGlobalIndex(verse)
        } else {
            setToWeeklyPick()
        }
    }
    
    init(quote: String, author: String, chapter: Int, verse: Int, bookmarked: Bool = false) {
        self.versesReader = VersesReader(currentVerse: Verse(text: quote, chapterNumber: chapter, verseNumber: verse, bookmarked: bookmarked))
    }
    
    /// Also used by widgets and notifications, which open the weekly verse even once it is finished.
    func setToVerseOfDay() {
        setToWeeklyPick()
        animateFromEndToken &+= 1
    }

    func setToChapterVerse(chapter: Int, verse: Int) {
        isWeeklyVerse = false
        versesReader.setCurrentByChapterVerse(chapter, verse)
        animateFromEndToken &+= 1
    }


}

// Main app-specific code
extension QuoteModel {

    private var thresholdInSeconds: Double {
        backgroundTimeRefreshThresholdHours * 60.0 * 60.0
    }

    var shareText: String {
        "\"\(quote.text)\"\n\(author)\n\(chapter).\(verse)\nSee more at: \(DeeplinkScheme.trackedAppStoreURL)"
    }

    var hasBookmarks: Bool {
        versesReader.hasBookmarks
    }

    func scenePhaseChange(from oldPhase: ScenePhase, to newPhase: ScenePhase) {
        if newPhase == .background {
            lastBackgroundedTime = Date()
            SharedDefaults.defaults.set(currentGlobalIndex, forKey: DefaultsKeys.lastReadVerse)
            versesReader.bookmarkedVersesModel.persistData()
        }
        else if newPhase == .inactive && oldPhase == .background {
            checkResetToQuoteOfDay()
        }
    }

    private func checkResetToQuoteOfDay() {
        if let lastBackgroundedTime = lastBackgroundedTime,
           lastBackgroundedTime.timeIntervalSinceNow.isLess(than: -thresholdInSeconds),
           Self.repeatsFinishedWeeklyVerse || !WeeklyLessonCompletion.isFinished() {
            setToVerseOfDay()
        }
    }

    func bookmarkTapped() {
        if bookmarked {
            versesReader.unbookmarkCurrentVerse()
        }
        else {
            versesReader.bookmarkCurrentVerse()
            viewBookmarkAddIndicator.toggle()
        }
    }

}

// MARK: - Weekly pick sync
extension QuoteModel {
    /// Records the week's lesson as done if that is the one just read, however the reader reached it.
    func lessonFinished(lessonIndex: Int, verses: ClosedRange<Int>, now: Date = Date()) {
        guard let pick = WeeklyPickSync.loadPick(forWeekOf: now) else { return }
        let pickVerse = VersesInfo.getIndexOfVerse(chapter: pick.chapter, verse: pick.verse)
        guard pick.lessonIndex == lessonIndex || verses.contains(pickVerse) else { return }
        WeeklyLessonCompletion.markFinished(now: now)
        SharedDefaults.defaults.set(currentGlobalIndex, forKey: DefaultsKeys.lastReadVerse)
    }

    private func setToWeeklyPick(for date: Date = Date()) {
        let pick = WeeklyPickSync.getOrComputePick(forWeekOf: date, with: weeklyHeuristic)
        versesReader.setCurrentByChapterVerse(pick.chapter, pick.verse)
        isWeeklyVerse = true
    }
}

