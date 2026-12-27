import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

/// Plays years of weeks for different readers. `WeeklyRotation` has no randomness, so these are exact.
struct WeeklyRotationTests {
    private let lessons = WeeklyLessons.loadBundled()!
    private let week: TimeInterval = 7 * 86400

    private func verse(_ c: Int, _ v: Int) -> Int { VersesInfo.getIndexOfVerse(chapter: c, verse: v) }
    private func text(_ i: Int) -> String { LessonCatalog.lesson(at: i) ?? "" }

    /// `saves` returns the verses bookmarked during a week, after that week's lesson was shown.
    private func play(_ weeks: Int, saves: (Int, ShownLesson) -> [Int] = { _, _ in [] }) -> [ShownLesson] {
        let name = "WeeklyRotationTests.\(UUID().uuidString)", d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        var saved: [[String: Any]] = [], history: [ShownLesson] = []
        for w in 1...weeks {
            let marks = WeeklyLessonPicker.bookmarks(in: lessons, defaults: d)
            guard let next = WeeklyRotation.next(in: lessons, history: history, bookmarks: marks) else { return history }
            history.append(ShownLesson(index: next.index, date: Double(w) * week, bookmark: next.bookmark))
            saved += saves(w, next).filter { v in !saved.contains { $0["index"] as? Int == v } }
                .map { ["index": $0, "ts": Double(w) * week] }
            d.set(try! JSONSerialization.data(withJSONObject: saved), forKey: DefaultsKeys.savedVersesV2)
        }
        return history
    }

    private func firstVerse(of lesson: Int) -> Int {
        let p = LessonCatalog.passages(at: lesson)[0]; return verse(p.chapter, p.start)
    }

    /// Readers with very different habits.
    private func readers(_ weeks: Int) -> [String: [ShownLesson]] {
        ["no bookmarks": play(weeks),
         "one bookmark": play(weeks) { w, _ in w == 1 ? [verse(2, 47)] : [] },
         "a few after week 4": play(weeks) { w, _ in w == 4 ? [verse(2, 14), verse(12, 13)] : [] },
         "every weekly lesson": play(weeks) { _, shown in [firstVerse(of: shown.index)] },
         "only craving verses": play(weeks) { w, _ in w <= 6 ? [verse(2, 62), verse(3, 37), verse(16, 21), verse(5, 23), verse(2, 59)] : [] },
         "verses in no lesson": play(weeks) { w, _ in [w * 5 % 700] }]
    }

    @Test func theFilesMatchTheLessons() throws {
        let count = try #require(LessonTextsIndex()).count
        #expect(lessons.order.sorted() == Array(0..<count))
        #expect(lessons.tags.count == count && lessons.related.count == count)
        #expect(lessons.related.joined().allSatisfy { (0..<count).contains($0) })
        #expect(lessons.nearest.values.allSatisfy { (0..<count).contains($0) })
    }

    @Test func firstFourWeeksAreTheSameForEveryone() {
        for (reader, weeks) in readers(4) { #expect(weeks.map(\.index) == Array(lessons.order.prefix(4)), "\(reader)") }
    }

    @Test func withoutBookmarksTheListIsFollowed() {
        #expect(play(122).map(\.index) == lessons.order)
    }

    @Test func backToBackWeeksAreNeverAlike() {
        for (reader, weeks) in readers(400) {
            let alike = zip(weeks, weeks.dropFirst()).filter { lessons.areAlike($0.index, $1.index) }
            #expect(alike.isEmpty, "\(reader): \(alike.map { "\(text($0.index)) → \(text($1.index))" })")
        }
    }

    @Test func nothingRepeatsUntilEveryLessonIsShown() {
        for (reader, weeks) in readers(400) {
            let first = weeks.map(\.index)
            let repeatAt = first.indices.first { first[..<$0].contains(first[$0]) }!
            #expect(repeatAt >= 118, "\(reader) repeats in week \(repeatAt + 1)")
            for (i, lesson) in first.enumerated() {
                #expect(!first[max(0, i - WeeklyRotation.minimumGap)..<i].contains(lesson), "\(reader), week \(i + 1)")
            }
            #expect(Set(first.prefix(140)).count == 122, "\(reader)")
        }
    }

    @Test func bookmarksTakeEveryOtherWeekAtMost() {
        for (_, weeks) in readers(100) {
            #expect(!zip(weeks, weeks.dropFirst()).contains { $0.bookmark != nil && $1.bookmark != nil })
        }
        let few = play(9) { w, _ in w == 4 ? [verse(2, 14), verse(12, 13)] : [] }
        #expect(few.map { $0.bookmark != nil } == [false, false, false, false, true, false, true, false, true])
    }

    /// Bookmarking this week's lesson is followed up on the very next week.
    @Test func bookmarkingTheCurrentLessonCountsRightAway() {
        let weeks = play(7) { w, shown in w == 6 ? [firstVerse(of: shown.index)] : [] }
        #expect(weeks[6].bookmark == firstVerse(of: weeks[5].index))
        #expect(lessons.related[weeks[5].index].contains(weeks[6].index))
    }

    @Test func removingEveryBookmarkGoesBackToTheList() {
        let history = lessons.order.prefix(6).enumerated().map { ShownLesson(index: $1, date: Double($0)) }
        #expect(WeeklyRotation.next(in: lessons, history: history, bookmarks: [])?.index == lessons.order[6])
    }

    /// Entries written before bookmarks were recorded still count as shown.
    @Test func olderHistoryIsRead() throws {
        let name = "WeeklyRotationTests.\(UUID().uuidString)", d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        d.set(try JSONSerialization.data(withJSONObject: [["index": 8, "ts": 100.0]]), forKey: DefaultsKeys.weeklyShownHistory)
        WeeklyShownHistory.append(ShownLesson(index: 6, date: 200, bookmark: 40), to: d)
        #expect(WeeklyShownHistory.load(from: d) == [ShownLesson(index: 8, date: 100), ShownLesson(index: 6, date: 200, bookmark: 40)])
    }
}
