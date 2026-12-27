import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

struct WeeklyPickSyncTests {
    private let cal = Calendar.current

    @Test func sundayStartLandsOnSundayAtStartOfDay() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let sunday = WeeklyPickSync.sundayStart(for: date)

        #expect(cal.component(.weekday, from: sunday) == 1)         // 1 == Sunday
        #expect(sunday <= date)                                     // never in the future
        #expect(cal.startOfDay(for: sunday) == sunday)              // midnight
        #expect(date.timeIntervalSince(sunday) < 7 * 24 * 3600)     // within the current week
    }

    @Test func nextSundayIsExactlyOneWeekAheadOfCurrent() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let sunday = WeeklyPickSync.sundayStart(for: date)
        let next = WeeklyPickSync.nextSundayStart(after: date)

        #expect(cal.component(.weekday, from: next) == 1)
        #expect(next > sunday)
        let days = cal.dateComponents([.day], from: sunday, to: next).day
        #expect(days == 7)
    }

    // MARK: - Time zones

    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!; return c
    }

    private func withCleanDefaults(_ body: (UserDefaults) -> Void) {
        let name = "WeeklyPickSyncTests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        body(d)
    }

    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private func pick(_ i: Int) -> WeeklyPick { WeeklyPick(lessonIndex: i, lessonText: "t\(i)", chapter: 2, verse: 47) }

    @Test func pickSurvivesTimeZoneChange() {
        withCleanDefaults { d in
            WeeklyPickSync.savePick(pick(7), forWeekOf: now, calendar: calendar("America/New_York"), defaults: d)
            for zone in ["America/Los_Angeles", "Asia/Tokyo"] {
                #expect(WeeklyPickSync.loadPick(forWeekOf: now, calendar: calendar(zone), defaults: d)?.lessonIndex == 7)
            }
        }
    }

    @Test func readsPickStoredByOlderBuild() {
        withCleanDefaults { d in
            let anchor = Int(WeeklyPickSync.sundayStart(for: now, calendar: calendar("America/New_York")).timeIntervalSince1970)
            d.set(["lessonIndex": 9, "lessonText": "x", "chapter": 1, "verse": 1] as [String: Any], forKey: "weekly_pick_\(anchor)")
            #expect(WeeklyPickSync.loadPick(forWeekOf: now, calendar: calendar("America/Los_Angeles"), defaults: d)?.lessonIndex == 9)
        }
    }

    @Test func savingPrunesAllButCurrentAndPreviousWeek() {
        withCleanDefaults { d in
            let ny = calendar("America/New_York")
            for w in 0..<4 { WeeklyPickSync.savePick(pick(w), forWeekOf: now.addingTimeInterval(Double(w) * 7 * 86400), calendar: ny, defaults: d) }
            let keys = d.dictionaryRepresentation().keys.filter { $0.hasPrefix("weekly_pick_") }
            #expect(keys.count == 2)
            #expect(WeeklyPickSync.loadPick(forWeekOf: now.addingTimeInterval(21 * 86400), calendar: ny, defaults: d)?.lessonIndex == 3)
        }
    }

    // MARK: - Finishing the week's lesson

    @Test func finishedLessonResumesReadingUntilTheNextWeek() {
        withCleanDefaults { d in
            let ny = calendar("America/New_York")
            func resume(_ date: Date, _ c: Calendar) -> Int? {
                WeeklyLessonCompletion.resumeVerse(verseCount: 701, now: date, calendar: c, defaults: d)
            }
            d.set(95, forKey: DefaultsKeys.lastReadVerse)
            #expect(resume(now, ny) == nil)                                    // not finished yet
            WeeklyLessonCompletion.markFinished(now: now, calendar: ny, defaults: d)
            #expect(resume(now, ny) == 95)
            #expect(resume(now, calendar("Asia/Tokyo")) == 95)                 // travel
            #expect(resume(now.addingTimeInterval(7 * 86400), ny) == nil)      // new week, new verse
            d.set(9999, forKey: DefaultsKeys.lastReadVerse)
            #expect(resume(now, ny) == nil)                                    // unusable position
        }
    }

    /// Regression: a week picked by the old 396-lesson version (2.1, lesson 61) had no lesson after updating.
    @Test func picksFromAnOlderLessonSetAreReplaced() throws {
        let catalog = try #require(LessonTextsIndex())
        let old = WeeklyPick(lessonIndex: 61, lessonText: "Stand firm in your duty despite emotional turmoil.", chapter: 2, verse: 1)
        let current = WeeklyPick(lessonIndex: 5, lessonText: try #require(catalog.text(forIndex: 5)), chapter: 2, verse: 2)
        #expect(!WeeklyPickSync.isCurrent(old, catalog: catalog))
        #expect(!WeeklyPickSync.isCurrent(WeeklyPick(lessonIndex: 999, lessonText: "x", chapter: 1, verse: 1), catalog: catalog))
        #expect(WeeklyPickSync.isCurrent(current, catalog: catalog))
    }

    // MARK: - Lesson rotation

    @Test func everyLessonIsShownBeforeAnyRepeats() {
        let order = [5, 2] + (0..<77).filter { $0 != 5 && $0 != 2 }
        var lastShown: [Int: TimeInterval] = [:]
        var picks: [Int] = []
        for week in 0..<154 {
            let pick = WeeklyShownHistory.next(in: order, lastShown: lastShown)!
            lastShown[pick] = Double(week)
            picks.append(pick)
        }
        #expect(Array(picks.prefix(77)) == order)
        #expect(Array(picks.suffix(77)) == order)   // then the same cycle again
    }

    // MARK: - Bookmark recency

    @Test func bookmarkTimesAreKeyedByLessonUsingTheNewest() {
        let v247 = VersesInfo.getIndexOfVerse(chapter: 2, verse: 47), v248 = VersesInfo.getIndexOfVerse(chapter: 2, verse: 48)
        let times = SattvicWeeklyHeuristic.lessonTimestamps(bookmarks: [v247: 100, v248: 200, 0: 300],
                                                           verseMap: ["2:47": 5, "2:48": 5])
        #expect(times == [5: 200])
    }

    // MARK: - Search

    @Test func blankOrInvalidEmbeddingsAreRejected() {
        #expect(!E5RetrieverEmbedder.isUsable([Float](repeating: 0, count: 384)))
        #expect(!E5RetrieverEmbedder.isUsable([.nan, 1]))
        #expect(!E5RetrieverEmbedder.isUsable([]))
        #expect(E5RetrieverEmbedder.isUsable([0.6, 0.8]))
    }

    /// End to end with the bundled models: a blank embedding would return lessons in file order.
    @Test func searchFindsTheGriefLesson() throws {
        let results = try #require(LessonSearchHelper()).search(text: "I'm grieving my father", topK: 3, retrieveTopK: 10)
        #expect(results.first?.text.localizedCaseInsensitiveContains("griev") == true)
        #expect(results.allSatisfy { $0.cosine > 0.5 })
    }
}
