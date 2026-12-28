import Foundation

// Shared App Group defaults for cross-process consistency (App + Widgets)
public enum SharedDefaults {
    // Update to your actual App Group identifier configured in entitlements
    private static let suiteName = "group.sattva"
    public static var defaults: UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }
}

/// The weekly lessons shown so far, oldest first. Stored as JSON `[{index, ts, bookmark?}]` in the App Group
/// under `DefaultsKeys.weeklyShownHistory`.
enum WeeklyShownHistory {
    static func load(from defaults: UserDefaults = SharedDefaults.defaults) -> [ShownLesson] {
        raw(in: defaults).compactMap { entry in
            guard let index = entry["index"] as? Int, let ts = entry["ts"] as? TimeInterval else { return nil }
            return ShownLesson(index: index, date: ts, bookmark: entry["bookmark"] as? Int)
        }.sorted { $0.date < $1.date }
    }

    static func append(_ shown: ShownLesson, to defaults: UserDefaults = SharedDefaults.defaults) {
        var entry: [String: Any] = ["index": shown.index, "ts": shown.date]
        entry["bookmark"] = shown.bookmark
        if let data = try? JSONSerialization.data(withJSONObject: raw(in: defaults) + [entry]) {
            defaults.set(data, forKey: DefaultsKeys.weeklyShownHistory)
        }
    }

    private static func raw(in defaults: UserDefaults) -> [[String: Any]] {
        defaults.data(forKey: DefaultsKeys.weeklyShownHistory)
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
    }
}

/// Time-zone-independent identity for a Sunday-based week.
///
/// A local Sunday midnight is a different instant in every time zone, so using it directly as a
/// key makes the same week look new after travel. This snaps it to midnight UTC on the same
/// Sunday. Local midnight is at most 14h from that instant and weeks are 168h apart, so rounding
/// to the nearest one is unambiguous. It also maps anchors stored by older builds onto the same
/// ID, so no stored data needs migrating.
enum WeekID {
    private static let secondsPerWeek = 7 * 24 * 3600
    private static let firstSunday = 3 * 24 * 3600   // 1970-01-04 00:00 UTC

    static func canonical(_ anchor: Int) -> Int {
        let weeks = (Double(anchor - firstSunday) / Double(secondsPerWeek)).rounded()
        return Int(weeks) * secondsPerWeek + firstSunday
    }

    static func id(for date: Date, calendar: Calendar = .current) -> Int {
        canonical(Int(WeeklyPickSync.sundayStart(for: date, calendar: calendar).timeIntervalSince1970))
    }

    static func previous(_ id: Int) -> Int { id - secondsPerWeek }
    static func next(_ id: Int) -> Int { id + secondsPerWeek }
}

public struct WeeklyPick {
    public let lessonIndex: Int
    public let lessonText: String
    public let chapter: Int
    public let verse: Int
}

/// Picks the weekly lesson from this device's history and bookmarks. The rules are in `WeeklyRotation`.
enum WeeklyLessonPicker {
    /// Picks a lesson and records it as shown.
    static func pick(for date: Date, defaults: UserDefaults = SharedDefaults.defaults) -> WeeklyPick {
        let texts = LessonTextsIndex(), units = LessonUnitsIndex()
        guard let lessons = WeeklyLessons.loadBundled(),
              var next = WeeklyRotation.next(in: lessons, history: WeeklyShownHistory.load(from: defaults),
                                             bookmarks: bookmarks(in: lessons, defaults: defaults)),
              let text = texts?.text(forIndex: next.index),
              let passage = units?.units(forEmbeddingIndex: next.index).first else {
            assertionFailure("The weekly lesson files are missing or don't match")
            return WeeklyPick(lessonIndex: 0, lessonText: "Lesson of the Week", chapter: 1, verse: 1)
        }
        next = ShownLesson(index: next.index, date: date.timeIntervalSince1970, bookmark: next.bookmark)
        WeeklyShownHistory.append(next, to: defaults)
        return WeeklyPick(lessonIndex: next.index, lessonText: text, chapter: passage.chapter, verse: passage.start)
    }

    /// The bookmarks that lead to a lesson. A verse in no lesson offers the closest one first, and a
    /// saved lesson counts as a bookmark on its first verse.
    static func bookmarks(in lessons: WeeklyLessons, defaults: UserDefaults) -> [WeeklyBookmark] {
        let lessonOfVerse = Bundle.main.url(forResource: "verse_to_lesson", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:]
        let texts = LessonTextsIndex()
        var offers: [Int: WeeklyBookmark] = [:]
        for (verse, date) in savedVerses(in: defaults) {
            let (chapter, number) = VersesInfo.getVerseFromIndex(idx: verse)
            let key = "\(chapter):\(number)"
            let own = lessonOfVerse[key], nearest = lessons.nearest[key]
            guard let lesson = own ?? nearest, lessons.related.indices.contains(lesson) else { continue }
            offers[verse] = WeeklyBookmark(verse: verse, date: date,
                                           lessons: (own == nil ? [lesson] : []) + lessons.related[lesson])
        }
        for saved in SavedLesson.load(from: defaults) {
            guard let lesson = texts?.index(of: saved.lesson), lessons.related.indices.contains(lesson) else { continue }
            let verse = saved.firstVerse, date = max(saved.ts, offers[verse]?.date ?? 0)
            offers[verse] = WeeklyBookmark(verse: verse, date: date, lessons: lessons.related[lesson])
        }
        return Array(offers.values)
    }

    /// Bookmark times by global verse index.
    private static func savedVerses(in defaults: UserDefaults) -> [Int: TimeInterval] {
        if let data = defaults.data(forKey: DefaultsKeys.savedVersesV2),
           let saved = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            return saved.reduce(into: [:]) { out, entry in
                if let index = entry["index"] as? Int { out[index] = entry["ts"] as? TimeInterval ?? 0 }
            }
        }
        // Saved by a version that kept no times.
        let legacy = defaults.array(forKey: DefaultsKeys.savedVerses) as? [Int] ?? []
        return Dictionary(legacy.map { ($0, 0) }, uniquingKeysWith: { a, _ in a })
    }
}

// MARK: - Weekly pick synchronization helpers
public struct WeeklyPickSync {
    private static let pickKeyPrefix = DefaultsKeys.weeklyPickPrefix

    public static func sundayStart(for date: Date, calendar cal: Calendar = .current) -> Date {
        // Return the start of the current week's Sunday (most recent Sunday, including today if Sunday)
        let startOfDay = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: startOfDay) // 1 = Sunday
        let daysSinceSunday = (weekday + 6) % 7 // 0 if Sunday, 1 if Monday, ... 6 if Saturday
        let thisSunday = cal.date(byAdding: .day, value: -daysSinceSunday, to: startOfDay)!
        return cal.startOfDay(for: thisSunday)
    }

    public static func nextSundayStart(after date: Date) -> Date {
        let thisSunday = sundayStart(for: date)
        if thisSunday > date {
            return thisSunday
        }
        let cal = Calendar.current
        let next = cal.date(byAdding: .day, value: 7, to: thisSunday)!
        return cal.startOfDay(for: next)
    }

    public static func loadPick(forWeekOf date: Date, calendar: Calendar = .current,
                                defaults: UserDefaults = SharedDefaults.defaults) -> WeeklyPick? {
        let week = WeekID.id(for: date, calendar: calendar)
        // Fall back to the upcoming week: old builds filed the current pick under it.
        guard let dict = storedPick(week: week, in: defaults)
                ?? storedPick(week: WeekID.next(week), in: defaults),
              let li = dict["lessonIndex"] as? Int,
              let lt = dict["lessonText"] as? String,
              let ch = dict["chapter"] as? Int,
              let vs = dict["verse"] as? Int else { return nil }
        return WeeklyPick(lessonIndex: li, lessonText: lt, chapter: ch, verse: vs)
    }

    public static func savePick(_ pick: WeeklyPick, forWeekOf date: Date, calendar: Calendar = .current,
                                defaults: UserDefaults = SharedDefaults.defaults) {
        let week = WeekID.id(for: date, calendar: calendar)
        let dict: [String: Any] = [
            "lessonIndex": pick.lessonIndex,
            "lessonText": pick.lessonText,
            "chapter": pick.chapter,
            "verse": pick.verse
        ]
        defaults.set(dict, forKey: pickKeyPrefix + String(week))
        // Prune older weekly picks: keep only current and previous week
        for (key, keyWeek) in pickKeys(in: defaults) where keyWeek != week && keyWeek != WeekID.previous(week) {
            defaults.removeObject(forKey: key)
        }
    }

    public static func getOrComputePick(forWeekOf date: Date) -> WeeklyPick {
        // The one choke point every pick consumer passes through — app and both widget
        // providers — so widget processes (which never run AppGroupMigration) also drop
        // lesson-index state left over from an older corpus before it filters a new pick.
        LessonCorpusMigration.resetStaleLessonStateIfNeeded()
        // A pick made before an update can point at a lesson that no longer exists, which would
        // leave the week without a lesson to finish or an explanation.
        if let existing = loadPick(forWeekOf: date), isCurrent(existing, catalog: LessonTextsIndex()) {
            return existing
        }
        let computed = WeeklyLessonPicker.pick(for: date)
        savePick(computed, forWeekOf: date)
        return computed
    }

    static func isCurrent(_ pick: WeeklyPick, catalog: LessonTextsIndex?) -> Bool {
        guard let catalog else { return true }
        return (0..<catalog.count).contains(pick.lessonIndex) && catalog.text(forIndex: pick.lessonIndex) == pick.lessonText
    }

    /// Migration: For users updating from versions that anchored picks to the upcoming Sunday,
    /// copy the legacy key's pick into the new current-week key if the new key is missing.
    /// Returns true if a migration occurred (i.e., we copied a legacy value).
    @discardableResult
    public static func migrateLegacyAnchorIfNeeded(now: Date = Date()) -> Bool {
        let defaults = SharedDefaults.defaults
        let week = WeekID.id(for: now)
        guard storedPick(week: week, in: defaults) == nil,
              let legacy = storedPick(week: WeekID.next(week), in: defaults) else { return false }
        // Keep both keys temporarily; prune will clean old keys later.
        defaults.set(legacy, forKey: pickKeyPrefix + String(week))
        return true
    }

    // (Removed DEBUG-only test helpers for production experience)

    /// Every stored pick key with the week it belongs to, whichever time zone wrote it.
    private static func pickKeys(in defaults: UserDefaults) -> [(key: String, week: Int)] {
        defaults.dictionaryRepresentation().keys.sorted().compactMap { key in
            guard key.hasPrefix(pickKeyPrefix), let anchor = Int(key.dropFirst(pickKeyPrefix.count)) else { return nil }
            return (key, WeekID.canonical(anchor))
        }
    }

    private static func storedPick(week: Int, in defaults: UserDefaults) -> [String: Any]? {
        if let exact = defaults.dictionary(forKey: pickKeyPrefix + String(week)) { return exact }
        // Keys written by older builds hold a local-midnight anchor instead of the week ID.
        return pickKeys(in: defaults).first { $0.week == week }.flatMap { defaults.dictionary(forKey: $0.key) }
    }
}
