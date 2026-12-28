import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

struct NotificationTapTests {
    @Test func weeklyNotificationOpensTheWeeklyVerse() throws {
        for id in ["regular_1798358400", "weekly_lesson_reminder_1", "streak_1"] {
            let url = try #require(NotificationTapRouter.url(forNotificationId: id))
            guard case .quoteOfTheDay = DeeplinkCoordinator().handleDeeplink(url) else {
                Issue.record("\(id) routed elsewhere"); return
            }
        }
        #expect(NotificationTapRouter.url(forNotificationId: "foreign_1") == nil)
    }
}

@MainActor
struct VersePagerTests {
    @Test func explanationIsAPageAfterTheLessonsLastVerse() {
        let pager = VersePager(verseCount: 5, index: 2)
        #expect(pager.pages == [0, 1, 2, 3, 4])
        pager.explanationFollows = 2
        #expect(pager.pages == [0, 1, 2, -1, 3, 4])
        pager.go(by: 1)
        #expect(pager.scrollPosition == VersePager.explanationPage)
        pager.didScroll(to: pager.scrollPosition!)
        #expect(pager.isOnExplanation && pager.selectedIndex == 2)   // still the verse before it
        pager.go(by: 1)
        #expect(pager.scrollPosition == 3)
        pager.didScroll(to: 3)
        #expect(!pager.isOnExplanation && pager.selectedIndex == 3)
        pager.go(by: -1)
        #expect(pager.scrollPosition == VersePager.explanationPage)
        pager.explanationFollows = 4   // the end of the book
        #expect(pager.pages.last == VersePager.explanationPage)
    }

    /// Each tap turns one page, counted from where a running turn ends.
    @Test func oneTapTurnsOnePage() {
        #expect(PageTurner.destination(from: 4, turningTo: nil, step: 1, pageCount: 10) == 5)
        #expect(PageTurner.destination(from: 4.7, turningTo: 5, step: 1, pageCount: 10) == 6)
        #expect(PageTurner.destination(from: 4.7, turningTo: 5, step: -1, pageCount: 10) == 4)
        #expect(PageTurner.destination(from: 0, turningTo: nil, step: -1, pageCount: 10) == nil)
        #expect(PageTurner.destination(from: 9, turningTo: nil, step: 1, pageCount: 10) == nil)
    }

    /// The verse being read is what a save applies to, so it has to follow every turn.
    @Test func aTurnReportsItsPage() {
        let pager = VersePager(verseCount: 10, index: 4)
        pager.explanationFollows = 4
        pager.didTurn(to: 5)
        #expect(pager.isOnExplanation && pager.selectedIndex == 4)
        pager.didTurn(to: 6)
        #expect(!pager.isOnExplanation && pager.selectedIndex == 5 && pager.scrollPosition == 5)
        pager.didTurn(to: 11)
        #expect(pager.selectedIndex == 5)
    }

    private func waitUntilIdle(_ pager: VersePager) async throws {
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            if !pager.isAnimating { return }
        }
        Issue.record("pager never settled")
    }

    /// Regression: a link arriving during the launch animation used to be overwritten by it.
    @Test func navigationDuringATransitionIsNotDropped() async throws {
        let pager = VersePager(verseCount: 701, index: 100)
        var settled: [Int] = []
        pager.onSettle = { settled.append($0) }
        pager.navigate(to: 100)
        #expect(pager.isAnimating)
        pager.navigate(to: 300)
        try await waitUntilIdle(pager)
        #expect(settled == [100, 300])
        #expect(pager.selectedIndex == 300 && pager.scrollPosition == 300)
    }

    /// However long a search takes, the pages stay out of sight until its verse is known.
    @Test(arguments: [1, 100]) func staysHiddenUntilTheVerseIsKnown(from start: Int) async throws {
        let pager = VersePager(verseCount: 701, index: start)
        pager.leave()
        try await Task.sleep(for: .seconds(1.5))
        #expect(pager.isAnimating && pager.opacity == 0 && pager.scrollPosition != start)
        pager.navigate(to: 300)
        try await waitUntilIdle(pager)
        #expect(pager.selectedIndex == 300 && pager.scrollPosition == 300 && pager.opacity == 1)
    }

    @Test func reduceMotionOnlyFades() async throws {
        let pager = VersePager(verseCount: 701, index: 100)
        pager.leave(reduceMotion: true)
        try await Task.sleep(for: .seconds(1.2))
        #expect(pager.opacity == 0 && pager.scrollPosition == 100)
        pager.navigate(to: 300)
        #expect(!pager.isAnimating && pager.selectedIndex == 300 && pager.opacity == 1)
    }

    /// Paging away fades out, so whatever follows must bring the verse back, even at the ends.
    @Test(arguments: [0, 50, 700]) func pageIsVisibleAfterAwayThenNavigate(target: Int) async throws {
        let pager = VersePager(verseCount: 701, index: 100)
        pager.leave()
        pager.navigate(to: target)
        try await waitUntilIdle(pager)
        #expect(pager.selectedIndex == target)
        #expect(pager.opacity == 1)
    }
}
