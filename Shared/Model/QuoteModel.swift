import Foundation
import SwiftUI

@Observable class QuoteModel {
    private var versesReader: VersesReader
    private var lastBackgroundedTime: Date?
    private let backgroundTimeRefreshThresholdHours: Double = 1

    var viewBookmarkAddIndicator: Bool = false
    // Increment this token to signal views to run an intro animation
    var animateFromEndToken: Int = 0
    /// Set when a shortcut asks for guidance, until the emotion wheel opens.
    var wantsGuidance = false
    /// Set while the verse on screen was opened as the weekly one, so that it is read as a lesson.
    private(set) var weeklyPick: WeeklyPick?
    private(set) var savedLessons = SavedLesson.load()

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
        setToWeeklyPick()
    }
    
    init(quote: String, author: String, chapter: Int, verse: Int, bookmarked: Bool = false) {
        self.versesReader = VersesReader(currentVerse: Verse(text: quote, chapterNumber: chapter, verseNumber: verse, bookmarked: bookmarked))
    }
    
    /// Also used by widgets and notifications.
    func setToVerseOfDay() {
        setToWeeklyPick()
        animateFromEndToken &+= 1
    }

    func askForGuidance() { wantsGuidance = true }

    func setToChapterVerse(chapter: Int, verse: Int) {
        weeklyPick = nil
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
        versesReader.hasBookmarks || !savedLessons.isEmpty
    }

    var bookmarkCount: Int { bookmarkedGlobalIndices.count + savedLessons.count }

    func isSaved(_ lesson: String, passage: UnitRange) -> Bool {
        savedLessons.contains { $0.lesson == lesson && $0.passage == passage }
    }

    func scenePhaseChange(from oldPhase: ScenePhase, to newPhase: ScenePhase) {
        if newPhase == .background {
            lastBackgroundedTime = Date()
            versesReader.bookmarkedVersesModel.persistData()
        }
        else if newPhase == .inactive && oldPhase == .background {
            checkResetToQuoteOfDay()
        }
    }

    private func checkResetToQuoteOfDay() {
        if let lastBackgroundedTime = lastBackgroundedTime,
           lastBackgroundedTime.timeIntervalSinceNow.isLess(than: -thresholdInSeconds) {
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
        // Saved right away: going to the background never happens if the app is killed or crashes.
        versesReader.bookmarkedVersesModel.persistData()
    }

    func lessonBookmarkTapped(_ lesson: String, passage: UnitRange) {
        if isSaved(lesson, passage: passage) {
            savedLessons.removeAll { $0.lesson == lesson && $0.passage == passage }
        } else {
            savedLessons.append(SavedLesson(lesson: lesson, passage: passage))
            viewBookmarkAddIndicator.toggle()
        }
        SavedLesson.save(savedLessons)
    }

}

// MARK: - Weekly pick sync
extension QuoteModel {
    private func setToWeeklyPick(for date: Date = Date()) {
        let pick = WeeklyPickSync.getOrComputePick(forWeekOf: date)
        versesReader.setCurrentByChapterVerse(pick.chapter, pick.verse)
        weeklyPick = pick
    }
}

