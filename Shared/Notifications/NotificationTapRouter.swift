import Foundation
import UserNotifications

/// Turns a notification tap into the same deep link a widget would open, so every way into the
/// app goes through one handler. `UNUserNotificationCenter` holds its delegate weakly: keep a
/// strong reference, and register it before launch finishes or cold-launch taps are lost.
final class NotificationTapRouter: NSObject, UNUserNotificationCenterDelegate {
    private let open: @MainActor (URL) -> Void

    init(open: @escaping @MainActor (URL) -> Void) {
        self.open = open
    }

    /// Keyed on the ID, so notifications queued by older builds route correctly too.
    static func url(forNotificationId id: String) -> URL? {
        guard WeeklyNotificationPlan.managedIdPrefixes.contains(where: { id.hasPrefix($0) }) else { return nil }
        return DeeplinkScheme.createDeeplink(path: .weeklyNotification)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let isTap = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        let url = isTap ? Self.url(forNotificationId: response.notification.request.identifier) : nil
        DispatchQueue.main.async {
            if let url { self.open(url) }
            completionHandler()
        }
    }
}
