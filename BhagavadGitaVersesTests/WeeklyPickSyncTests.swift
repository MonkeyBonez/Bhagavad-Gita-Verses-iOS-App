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

    /// Regression: a week picked by the old 396-lesson version (2.1, lesson 61) had no lesson after updating.
    @Test func picksFromAnOlderLessonSetAreReplaced() throws {
        let catalog = try #require(LessonTextsIndex())
        let old = WeeklyPick(lessonIndex: 61, lessonText: "Stand firm in your duty despite emotional turmoil.", chapter: 2, verse: 1)
        let current = WeeklyPick(lessonIndex: 5, lessonText: try #require(catalog.text(forIndex: 5)), chapter: 2, verse: 2)
        #expect(!WeeklyPickSync.isCurrent(old, catalog: catalog))
        #expect(!WeeklyPickSync.isCurrent(WeeklyPick(lessonIndex: 999, lessonText: "x", chapter: 1, verse: 1), catalog: catalog))
        #expect(WeeklyPickSync.isCurrent(current, catalog: catalog))
    }

    // MARK: - Search

    @Test func blankOrInvalidEmbeddingsAreRejected() {
        #expect(!E5RetrieverEmbedder.isUsable([Float](repeating: 0, count: 384)))
        #expect(!E5RetrieverEmbedder.isUsable([.nan, 1]))
        #expect(!E5RetrieverEmbedder.isUsable([]))
        #expect(E5RetrieverEmbedder.isUsable([0.6, 0.8]))
    }

    /// End to end with the bundled models: a blank embedding would return lessons in file order.
    @Test func searchFindsTheForgivenessLesson() throws {
        let results = try #require(LessonSearchHelper()).search(text: "How do I forgive someone?", topK: 3, retrieveTopK: 10)
        #expect(results.contains { $0.text.localizedCaseInsensitiveContains("forgiv") })
        #expect(results.allSatisfy { $0.cosine > 0.5 })
    }

    /// Every weekly pick has to open as a lesson, on its first passage.
    @Test func weeklyPicksLandOnAPassageOfTheirLesson() {
        withCleanDefaults { d in
            let pick = WeeklyLessonPicker.pick(for: now, defaults: d)
            let first = LessonCatalog.passages(at: pick.lessonIndex).first
            #expect(pick.lessonText == "Act without attachment to the outcome.")
            #expect(first?.chapter == pick.chapter && first?.start == pick.verse)
            #expect(LessonCatalog.lesson(at: pick.lessonIndex) == pick.lessonText)
            #expect(WeeklyShownHistory.load(from: d) == [ShownLesson(index: pick.lessonIndex, date: now.timeIntervalSince1970)])
        }
    }
}
