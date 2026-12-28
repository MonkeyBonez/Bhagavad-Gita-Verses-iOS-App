import Foundation

enum OnboardingState {
    private static let completedKey = DefaultsKeys.onboardingCompleted

    static var hasCompleted: Bool {
        SharedDefaults.defaults.bool(forKey: completedKey)
    }

    enum LaunchPage { case onboarding, update }

    /// What to show over the app at launch: onboarding for someone new, and the page about the
    /// 4.0 update, once, for someone who finished onboarding in an earlier version.
    static func launchPage(defaults: UserDefaults = SharedDefaults.defaults) -> LaunchPage? {
        guard defaults.bool(forKey: completedKey) else { return .onboarding }
        return defaults.bool(forKey: DefaultsKeys.updatePageSeenV4) ? nil : .update
    }

    static func markUpdateSeen(defaults: UserDefaults = SharedDefaults.defaults) {
        defaults.set(true, forKey: DefaultsKeys.updatePageSeenV4)
    }

    static func markCompleted(defaults: UserDefaults = SharedDefaults.defaults) {
        defaults.set(true, forKey: completedKey)
        markUpdateSeen(defaults: defaults) // nothing is new to someone who just arrived
        defaults.set(WeekID.id(for: Date()), forKey: DefaultsKeys.onboardingWeek)
    }
}


