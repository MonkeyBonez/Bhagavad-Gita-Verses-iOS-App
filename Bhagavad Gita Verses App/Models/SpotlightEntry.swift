import CoreSpotlight
import Foundation

/// The one result this app adds to iPhone search. Spotlight matches the app itself only by its
/// name, so this answers to "Gita" and the app's old name, and opens the weekly verse.
enum SpotlightEntry {
    static var item: CSSearchableItem {
        let details = CSSearchableItemAttributeSet(contentType: .text)
        // In testing Spotlight matched only the title: keywords, alternate names and the description did nothing
        details.title = "Sattvic (Sattva): \(VersesInfo.author)"
        details.displayName = details.title
        details.contentDescription = "Open this week’s lesson"
        // Its ID is the deep link it opens
        let item = CSSearchableItem(uniqueIdentifier: DeeplinkScheme.createDeeplink(path: .weeklyNotification).absoluteString,
                                    domainIdentifier: nil, attributeSet: details)
        item.expirationDate = .distantFuture // it vanishes after a month otherwise
        return item
    }

    /// Safe to call on every launch: the same ID replaces the entry rather than adding another.
    static func add() async {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        try? await CSSearchableIndex.default().indexSearchableItems([item])
    }

    /// The deep link behind a tapped result.
    static func url(for activity: NSUserActivity) -> URL? {
        guard activity.activityType == CSSearchableItemActionType,
              let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return nil }
        return URL(string: id)
    }
}
