import Foundation
import WidgetKit

/// The two things the app asks for, both at the end of a weekly lesson and never after guidance,
/// where someone may have just said that they are grieving.
enum Nudge: Equatable {
    case widget, rating

    /// What the reader has done and been asked so far.
    struct History: Equatable {
        /// Nil for people who had the app before this was recorded.
        var onboardingWeek: Int?
        /// Weeks whose weekly lesson was finished, this one included.
        var finishedWeeks: Set<Int> = []
        /// Weeks the app was opened.
        var openedWeeks: Set<Int> = []
        var widgetOffers: [Date] = []
        var ratingRequests: [Date] = []
    }

    /// What to ask at the end of this week's lesson, if anything. The widget goes first, because it
    /// helps the reader. The two never share a week.
    static func next(_ history: History, hasWidget: Bool, now: Date, calendar: Calendar = .current) -> Nudge? {
        let week = WeekID.id(for: now, calendar: calendar)
        let asked = history.widgetOffers + history.ratingRequests
        guard !asked.contains(where: { WeekID.id(for: $0, calendar: calendar) == week }) else { return nil }

        if !hasWidget, history.onboardingWeek != week, history.widgetOffers.count < 2,
           isPast(history.widgetOffers.max(), months: 1, now, calendar) {
            return .widget
        }
        // Finished lessons weren't counted before, so for earlier readers the weeks they came count.
        let weeks = history.onboardingWeek == nil ? history.finishedWeeks.union(history.openedWeeks) : history.finishedWeeks
        if weeks.count >= 2, isPast(history.ratingRequests.max(), months: 3, now, calendar) { return .rating }
        return nil
    }

    private static func isPast(_ last: Date?, months: Int, _ now: Date, _ calendar: Calendar) -> Bool {
        guard let last, let due = calendar.date(byAdding: .month, value: months, to: last) else { return true }
        return now >= due
    }
}

/// Keeps the history in the App Group.
enum NudgeStore {
    static func history(in defaults: UserDefaults = SharedDefaults.defaults) -> Nudge.History {
        func dates(_ key: String) -> [Date] {
            (defaults.array(forKey: key) as? [Double] ?? []).map(Date.init(timeIntervalSince1970:))
        }
        return Nudge.History(onboardingWeek: defaults.object(forKey: DefaultsKeys.onboardingWeek) as? Int,
                             finishedWeeks: Set(defaults.array(forKey: DefaultsKeys.finishedLessonWeeks) as? [Int] ?? []),
                             openedWeeks: Set((defaults.array(forKey: DefaultsKeys.openedWeekAnchors) as? [Int] ?? []).map(WeekID.canonical)),
                             widgetOffers: dates(DefaultsKeys.widgetOffers), ratingRequests: dates(DefaultsKeys.ratingRequests))
    }

    static func recordFinishedLesson(now: Date = Date(), in defaults: UserDefaults = SharedDefaults.defaults) {
        let weeks = history(in: defaults).finishedWeeks.union([WeekID.id(for: now)])
        defaults.set(weeks.sorted(), forKey: DefaultsKeys.finishedLessonWeeks)
    }

    static func record(_ nudge: Nudge, now: Date = Date(), in defaults: UserDefaults = SharedDefaults.defaults) {
        let key = nudge == .widget ? DefaultsKeys.widgetOffers : DefaultsKeys.ratingRequests
        defaults.set((defaults.array(forKey: key) as? [Double] ?? []) + [now.timeIntervalSince1970], forKey: key)
    }

    /// Whether a widget is on the Home Screen or Lock Screen. Says yes when iOS can't tell, so
    /// that nobody is offered what they already have.
    static func hasWidget() async -> Bool {
        await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                continuation.resume(returning: (try? result.get()).map { !$0.isEmpty } ?? true)
            }
        }
    }
}
