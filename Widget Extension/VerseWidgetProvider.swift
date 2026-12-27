import WidgetKit
import SwiftUI

struct VerseWidgetProvider: TimelineProvider {
    private let heuristic: SattvicWeeklyHeuristic = {
        let url = Bundle.main.url(forResource: "verse_to_lesson", withExtension: "json")
        return SattvicWeeklyHeuristic(verseToLessonJSON: url)
    }()
    func placeholder(in context: Context) -> VerseEntry {
        VerseEntry(date: Date(), verse: "Wisdom has a way of finding you when you least expect it")
    }

    func getSnapshot(in context: Context, completion: @escaping (VerseEntry) -> ()) {
        let now = Date()
        let pick = WeeklyPickSync.getOrComputePick(forWeekOf: now, with: heuristic)
        let versesReader = VersesReader()
        let verseText = versesReader.verse(atGlobalIndex: VersesInfo.getIndexOfVerse(chapter: pick.chapter, verse: pick.verse)).text
        let entry = VerseEntry(date: now, verse: verseText)
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VerseEntry>) -> ()) {
        let now = Date()
        let versesReader = VersesReader()
        // Current week pick
        let currentPick = WeeklyPickSync.getOrComputePick(forWeekOf: now, with: heuristic)
        let currentText = versesReader.verse(atGlobalIndex: VersesInfo.getIndexOfVerse(chapter: currentPick.chapter, verse: currentPick.verse)).text
        let currentEntry = VerseEntry(date: now, verse: currentText)

        let nextRefresh = WeeklyPickSync.nextSundayStart(after: now)
        let timeline = Timeline(entries: [currentEntry], policy: .after(nextRefresh))
        completion(timeline)
    }

}

struct VerseEntry: TimelineEntry {
    let date: Date
    let verse: String
}
