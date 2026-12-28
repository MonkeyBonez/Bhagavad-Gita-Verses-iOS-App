import Foundation
struct DeeplinkScheme {
    static let app = "bhagavadgitaverses"
    static func createDeeplink(path: DeeplinkPaths?) -> URL {
        return URL(string: "\(app)://bhagavadgitaverses/\(path ?? .empty)")!
    }
    static let appstoreUrl = "https://apps.apple.com/app/sattvic/id6746705264"
    static let trackedAppStoreURL = "https://rb.gy/h4hrpd"
    /// Opens the App Store on its review form.
    static let writeReviewURL = URL(string: appstoreUrl + "?action=write-review")!
}

enum DeeplinkPaths: String, CaseIterable {
    case empty = ""
    case lockScreenWidget = "lockScreenWidget"
    case verseOfDayIntent = "verseOfDayIntent"
    case homeScreenWidget = "homeScreenWidget"
    case weeklyNotification = "weeklyNotification"
    case verse = "verse" // e.g., bhagavadgitaverses://bhagavadgitaverses/verse?chapter=2&verse=47
}

enum DeeplinkActions {
    case none
    case quoteOfTheDay
    case openVerse(chapter: Int, verse: Int)
}
