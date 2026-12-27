import WidgetKit
import SwiftUI

struct QuoteWidgetProvider: TimelineProvider {
    private let heuristic: SattvicWeeklyHeuristic = {
        let url = Bundle.main.url(forResource: "verse_to_lesson", withExtension: "json")
        return SattvicWeeklyHeuristic(verseToLessonJSON: url)
    }()
    func placeholder(in context: Context) -> QuoteEntry {
        QuoteEntry(date: Date(), quote: "Wisdom has a way of finding you when you least expect it")
    }

    func getSnapshot(in context: Context, completion: @escaping (QuoteEntry) -> ()) {
        let now = Date()
        let pick = WeeklyPickSync.getOrComputePick(forWeekOf: now, with: heuristic)
        let entry = QuoteEntry(date: now, quote: pick.lessonText)
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuoteEntry>) -> ()) {
        let now = Date()
        // Current week pick
        let currentPick = WeeklyPickSync.getOrComputePick(forWeekOf: now, with: heuristic)
        let currentEntry = QuoteEntry(date: now, quote: currentPick.lessonText)

        let nextRefresh = WeeklyPickSync.nextSundayStart(after: now)
        let timeline = Timeline(entries: [currentEntry], policy: .after(nextRefresh))
        completion(timeline)
    }

}

struct QuoteEntry: TimelineEntry {
    let date: Date
    let quote: String
}
