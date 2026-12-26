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

    /// Paging away fades out, so whatever follows must bring the verse back, even at the ends.
    @Test(arguments: [0, 50, 700]) func pageIsVisibleAfterAwayThenNavigate(target: Int) async throws {
        let pager = VersePager(verseCount: 701, index: 100)
        pager.animateAway()
        pager.navigate(to: target)
        try await waitUntilIdle(pager)
        #expect(pager.selectedIndex == target)
        #expect(pager.opacity == 1)
    }
}
