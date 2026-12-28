import Foundation

/// Invalidates lesson-index-keyed state when the lesson corpus is replaced.
///
/// Lesson "ids" are array positions in `lessons_meta.json`, not stable identifiers — when the
/// corpus went from 396 generated lessons to 77 curated ones, and then to 122, index 12 stopped meaning what it
/// used to mean, and the V2 assets dropped the `old_cluster_id` link that could have mapped the
/// two. So old indices can't be translated, only discarded: `weekly_shown_history` (the
/// weekly lessons shown so far) would otherwise suppress arbitrary *new* lessons
/// for months.
///
/// Deliberately narrow: bookmarks are keyed by verse or lesson text and survive a corpus change untouched (the
/// weekly picker re-maps them through the current `verse_to_lesson.json` at pick time), and
/// the persisted weekly picks cache their own text and self-prune within two weeks, so the
/// current week's pick is left alone rather than yanked mid-week.
enum LessonCorpusMigration {

    /// Identifies the shipped lesson corpus. **Bump this whenever a regeneration changes the
    /// lesson count or their order** — index meanings shift either way. `versionConstant`
    /// tests pin the numeric suffix against the bundled corpus so drift fails CI.
    static let currentVersion = "v4-122"

    /// Runs the reset once per corpus version. Safe to call on every launch and from every
    /// process (app + widgets); the stamped marker makes it idempotent.
    static func resetStaleLessonStateIfNeeded(defaults: UserDefaults = SharedDefaults.defaults) {
        guard defaults.string(forKey: DefaultsKeys.lessonCorpusVersion) != currentVersion else { return }

        // Write an EMPTY history rather than removing the key: `AppGroupMigration` copies
        // `weeklyShownHistory` from standard defaults whenever the App Group value is *absent*,
        // so deleting it here would let a later migration pass resurrect the stale indices.
        if let empty = try? JSONSerialization.data(withJSONObject: [] as [[String: Any]]) {
            defaults.set(empty, forKey: DefaultsKeys.weeklyShownHistory)
        }
        defaults.set(currentVersion, forKey: DefaultsKeys.lessonCorpusVersion)
    }
}
