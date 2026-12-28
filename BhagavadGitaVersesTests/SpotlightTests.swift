import CoreSpotlight
import Foundation
import Testing
@testable import Bhagavad_Gita_Verses

struct SpotlightTests {
    @Test func theOldNameAndGitaFindTheWeeklyVerse() throws {
        let item = SpotlightEntry.item
        let title = try #require(item.attributeSet.title)
        #expect(title.contains("Sattva)") && title.contains("Bhagavad Gita"))
        #expect(item.expirationDate == .distantFuture)

        let tap = NSUserActivity(activityType: CSSearchableItemActionType)
        tap.userInfo = [CSSearchableItemActivityIdentifier: item.uniqueIdentifier]
        guard case .quoteOfTheDay = DeeplinkCoordinator().handleDeeplink(try #require(SpotlightEntry.url(for: tap))) else {
            Issue.record("routed elsewhere"); return
        }
        #expect(SpotlightEntry.url(for: NSUserActivity(activityType: "other")) == nil)
    }

    @Test func theGuidanceShortcutAsksForGuidance() {
        guard case .guidance = DeeplinkCoordinator().handleDeeplink(DeeplinkScheme.createDeeplink(path: .guidance)) else {
            Issue.record("routed elsewhere"); return
        }
    }
}
