import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

struct NudgeTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: start)! }
    private func week(_ n: Int) -> Int { WeekID.id(for: day(n * 7)) }

    @Test func nothingInTheOnboardingWeek() {
        let history = Nudge.History(onboardingWeek: week(0), finishedWeeks: [week(0)])
        #expect(Nudge.next(history, hasWidget: false, now: start) == nil)
        #expect(Nudge.next(history, hasWidget: true, now: start) == nil)
    }

    @Test func widgetComesFirstThenTheRatingAWeekLater() {
        var history = Nudge.History(onboardingWeek: week(0), finishedWeeks: [week(0), week(1)])
        #expect(Nudge.next(history, hasWidget: false, now: day(7)) == .widget)
        history.widgetOffers = [day(7)]
        #expect(Nudge.next(history, hasWidget: false, now: day(7)) == nil)
        // Even if they add the widget straight away, the rating waits for another week.
        #expect(Nudge.next(history, hasWidget: true, now: day(7)) == nil)
        history.finishedWeeks.insert(week(2))
        #expect(Nudge.next(history, hasWidget: false, now: day(14)) == .rating)
    }

    @Test func ratingNeedsTwoFinishedWeeks() {
        var history = Nudge.History(onboardingWeek: week(0), finishedWeeks: [week(3)], openedWeeks: [week(1), week(2), week(3)])
        #expect(Nudge.next(history, hasWidget: true, now: day(21)) == nil)
        history.finishedWeeks.insert(week(4))
        #expect(Nudge.next(history, hasWidget: true, now: day(28)) == .rating)
    }

    /// Someone updating from a version that didn't count finished lessons.
    @Test func openedWeeksCountForEarlierReaders() {
        let history = Nudge.History(finishedWeeks: [week(3)], openedWeeks: [week(1), week(3)])
        #expect(Nudge.next(history, hasWidget: true, now: day(21)) == .rating)
        #expect(Nudge.next(history, hasWidget: false, now: day(21)) == .widget)
    }

    @Test func widgetIsOfferedTwiceAtMostAMonthApart() {
        var history = Nudge.History(onboardingWeek: week(0), finishedWeeks: [week(1)], widgetOffers: [day(7)])
        #expect(Nudge.next(history, hasWidget: false, now: day(28)) == nil)
        #expect(Nudge.next(history, hasWidget: false, now: day(42)) == .widget)
        history.widgetOffers.append(day(42))
        #expect(Nudge.next(history, hasWidget: false, now: day(400)) == nil)
    }

    @Test func ratingsAreThreeMonthsApart() {
        let history = Nudge.History(finishedWeeks: [week(1), week(2)], ratingRequests: [day(14)])
        #expect(Nudge.next(history, hasWidget: true, now: day(14 + 80)) == nil)
        #expect(Nudge.next(history, hasWidget: true, now: day(14 + 95)) == .rating)
    }

    @Test func storeRemembers() {
        let name = "NudgeTests", defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        NudgeStore.recordFinishedLesson(now: start, in: defaults)
        NudgeStore.recordFinishedLesson(now: start, in: defaults)
        NudgeStore.record(.widget, now: start, in: defaults)
        #expect(NudgeStore.history(in: defaults) == Nudge.History(finishedWeeks: [week(0)], widgetOffers: [start]))
    }
}
