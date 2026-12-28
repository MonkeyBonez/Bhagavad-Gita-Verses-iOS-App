import Foundation

/// Centralized UserDefaults key strings shared across the app, widgets, and app intent extensions.
///
/// The string values must remain byte-identical to previously shipped versions — changing one
/// orphans existing user data. Add new keys here rather than inlining literals at call sites.
public enum DefaultsKeys {
    /// Legacy bookmark storage: `[Int]` of global verse indices.
    public static let savedVerses = "SavedVerses"
    /// Current bookmark storage: JSON `[{index, ts}]`.
    public static let savedVersesV2 = "SavedVersesV2"
    /// Saved lesson explanations: JSON of `[SavedLesson]`.
    public static let savedLessons = "saved_lessons"
    /// Weekly "already shown" history: JSON `[{index, ts}]`.
    public static let weeklyShownHistory = "weekly_shown_history"
    /// Prefix for per-week pick keys (`weekly_pick_<anchorTs>`).
    public static let weeklyPickPrefix = "weekly_pick_"
    /// Obsolete legacy notification map. No longer written; the notification reconcile
    /// actively deletes it. Kept so the cleanup call can target the exact key string.
    public static let weeklyNotifScheduledMap = "weekly_notif_scheduled_map"
    /// Sunday anchors (epoch seconds) of weeks the app was opened at least once.
    /// Engagement history, kept for future progress/streak features. Stored as `[Int]`.
    public static let openedWeekAnchors = "opened_week_anchors"
    /// Obsolete one-shot flag from the superseded v2 notification migration.
    /// Actively deleted during notification reconcile; kept so cleanup targets the exact key.
    public static let legacyNotifMigratedV2 = "notif_migrated_v2"
    /// Whether onboarding has been completed. Stored as `Bool`; absent = not completed.
    public static let onboardingCompleted = "onboarding_completed_v1"
    /// Whether the one-time page about the 4.0 update was seen, or never needed. Stored as `Bool`.
    public static let updatePageSeenV4 = "update_page_seen_v4"
    /// Timestamp of the last widget-timeline refresh anchor.
    public static let lastWidgetRefreshAnchorTs = "last_widget_refresh_anchor_ts"
    /// One-shot flag for the (broken, superseded) v1 App Group migration.
    public static let appGroupMigratedV1 = "app_group_migrated_v1_debug"
    /// One-shot flag for the corrected v2 App Group migration.
    public static let appGroupMigratedV2 = "app_group_migrated_v2"
    /// Marks which lesson corpus the stored lesson-index-keyed state belongs to. Compared
    /// against `LessonCorpusMigration.currentVersion`; a mismatch triggers a one-shot reset
    /// of that state (`weeklyShownHistory`), because lesson "ids" are array positions and do
    /// not survive a corpus change. Verse-keyed state (bookmarks) is never touched.
    public static let lessonCorpusVersion = "lesson_corpus_version"
    /// Whether the one-time "tap dotted words" tip has been dismissed or used. Stored as `Bool`.
    public static let definitionHintSeen = "definition_hint_seen"
    /// `WeekID` of the week onboarding was finished. Absent for people who had the app before this was recorded.
    public static let onboardingWeek = "onboarding_week"
    /// `WeekID`s of weeks whose weekly lesson was read to its explanation. Stored as `[Int]`.
    public static let finishedLessonWeeks = "finished_lesson_weeks"
    /// When the widget was offered and a rating was asked for, in epoch seconds. Stored as `[Double]`.
    public static let widgetOffers = "widget_offers"
    public static let ratingRequests = "rating_requests"
}
