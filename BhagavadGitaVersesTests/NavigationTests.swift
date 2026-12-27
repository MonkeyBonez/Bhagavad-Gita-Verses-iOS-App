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
struct GuidanceRankingTests {
    @Test func appleRankingRequiresThreeDistinctCatalogIDs() {
        #expect(GuidanceSearch.validAppleIDs([0, 1, 76], catalogCount: 77))
        #expect(!GuidanceSearch.validAppleIDs([0, 1], catalogCount: 77))
        #expect(!GuidanceSearch.validAppleIDs([0, 1, 1], catalogCount: 77))
        #expect(!GuidanceSearch.validAppleIDs([0, 1, 77], catalogCount: 77))
        #expect(!GuidanceSearch.validAppleIDs([-1, 1, 2], catalogCount: 77))
        #expect(!GuidanceSearch.validAppleIDs([0, 1, 2], catalogCount: 0))
        #expect(!GuidanceSearch.validAppleIDs([0, 1, 2], catalogCount: -1))
    }

    @Test func bundledCatalogHasTextForEveryAppleID() throws {
        let index = try #require(LessonTextsIndex())
        #expect(index.count > 0)
        for id in 0..<index.count {
            #expect(index.text(forIndex: id)?.isEmpty == false)
        }
    }

    @Test func appleSuccessSkipsMiniLM() async {
        var fallbackCalled = false
        let verse = await GuidanceSearch.chooseVerse(apple: { 0 }, fallback: {
            fallbackCalled = true
            return 42
        })
        #expect(verse == 0)
        #expect(!fallbackCalled)
    }

    @Test func unavailableOrRefusedAppleUsesMiniLM() async {
        let verse = await GuidanceSearch.chooseVerse(apple: { nil }, fallback: { 42 })
        #expect(verse == 42)
        let missing = await GuidanceSearch.chooseVerse(apple: { nil as Int? }, fallback: { nil })
        #expect(missing == nil)
    }
}

@MainActor
struct VersePagerTests {
    @Test func explanationIsAPageAfterTheLessonsLastVerse() {
        let pager = VersePager(verseCount: 5, index: 2)
        #expect(pager.pages == [0, 1, 2, 3, 4])
        pager.explanationFollows = 2
        #expect(pager.pages == [0, 1, 2, -1, 3, 4])
        pager.goToNext(animated: false)
        #expect(pager.scrollPosition == VersePager.explanationPage)
        pager.didScroll(to: pager.scrollPosition!)
        #expect(pager.isOnExplanation && pager.selectedIndex == 2)   // still the verse before it
        pager.goToNext(animated: false)
        #expect(pager.scrollPosition == 3)
        pager.didScroll(to: 3)
        #expect(!pager.isOnExplanation && pager.selectedIndex == 3)
        pager.goToPrevious(animated: false)
        #expect(pager.scrollPosition == VersePager.explanationPage)
        pager.explanationFollows = 4   // the end of the book
        #expect(pager.pages.last == VersePager.explanationPage)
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

    /// Pages keep turning, faintly, for as long as a search takes, even past the start of the book.
    @Test func keepsFlippingUntilTheVerseIsKnown() async throws {
        let pager = VersePager(verseCount: 701, index: 1)
        pager.flipUntilNavigated()
        try await Task.sleep(for: .seconds(1.5))
        let before = pager.scrollPosition
        try await Task.sleep(for: .seconds(0.7))
        #expect(pager.isAnimating && pager.scrollPosition != before)
        #expect(pager.opacity > 0 && pager.opacity < 0.5)
        pager.navigate(to: 300)
        try await waitUntilIdle(pager)
        #expect(pager.selectedIndex == 300 && pager.scrollPosition == 300 && pager.opacity == 1)
    }

    /// Paging away fades out, so whatever follows must bring the verse back, even at the ends.
    @Test(arguments: [0, 50, 700]) func pageIsVisibleAfterAwayThenNavigate(target: Int) async throws {
        let pager = VersePager(verseCount: 701, index: 100)
        pager.flipUntilNavigated()
        pager.navigate(to: target)
        try await waitUntilIdle(pager)
        #expect(pager.selectedIndex == target)
        #expect(pager.opacity == 1)
    }
}
