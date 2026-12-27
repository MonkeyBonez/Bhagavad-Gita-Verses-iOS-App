import Foundation

/// What the weekly lesson is chosen from, decided ahead of time. Built by
/// `utils/lesson_regen_v2/build_weekly_lessons.py`. Lessons are indices into `lessons_meta.json`.
struct WeeklyLessons: Decodable {
    /// Every lesson, in the order someone without bookmarks reads them.
    let order: [Int]
    /// Topics and themes of each lesson. Two lessons sharing one are too alike for back-to-back weeks.
    let tags: [[Int]]
    /// What goes well after each lesson, best first.
    let related: [[Int]]
    /// The closest lesson to a verse that is in none, keyed "chapter:verse".
    let nearest: [String: Int]

    static func loadBundled() -> WeeklyLessons? {
        guard let url = Bundle.main.url(forResource: "weekly_lessons", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WeeklyLessons.self, from: data)
    }

    func areAlike(_ a: Int, _ b: Int) -> Bool { !Set(tags[a]).isDisjoint(with: tags[b]) }
}

/// A lesson that was the weekly one.
struct ShownLesson: Equatable {
    let index: Int
    let date: TimeInterval
    /// The bookmarked verse it followed up on, or nil if it came from the list.
    var bookmark: Int?
}

/// A bookmarked verse, by global index.
struct WeeklyBookmark: Equatable {
    let verse: Int
    let date: TimeInterval
    /// Lessons to offer for it, best first.
    let lessons: [Int]
}

/// Chooses the weekly lesson. The same history and bookmarks always give the same lesson.
///
/// 1. The first four weeks are the same for everyone.
/// 2. After that every other week follows up on a bookmark, if one has a lesson to offer.
/// 3. Back-to-back weeks never share a topic or theme; a lesson passed over for that waits its turn.
/// 4. Nothing repeats until every lesson has been shown.
enum WeeklyRotation {
    static let fixedWeeks = 4
    /// Keeps the end of one round out of the start of the next.
    static let minimumGap = 26

    static func next(in lessons: WeeklyLessons, history: [ShownLesson], bookmarks: [WeeklyBookmark]) -> ShownLesson? {
        let history = history.filter { lessons.tags.indices.contains($0.index) }
        var timesShown: [Int: Int] = [:], lastShown: [Int: Int] = [:]
        for (week, shown) in history.enumerated() {
            timesShown[shown.index, default: 0] += 1
            lastShown[shown.index] = week
        }
        let round = lessons.order.map { timesShown[$0, default: 0] }.min() ?? 0
        let recent = Set(history.suffix(minimumGap).map(\.index))
        func isDue(_ lesson: Int) -> Bool { timesShown[lesson, default: 0] == round && !recent.contains(lesson) }
        func fits(_ lesson: Int) -> Bool { history.last.map { !lessons.areAlike($0.index, lesson) } ?? true }

        if history.count >= fixedWeeks, history.last?.bookmark == nil {
            // The newest bookmark not followed up on yet, then the one followed up on longest ago.
            var followed: [Int: Int] = [:]
            for (week, shown) in history.enumerated() { if let verse = shown.bookmark { followed[verse] = week } }
            let queue = bookmarks.sorted {
                let (a, b) = (followed[$0.verse] ?? -1, followed[$1.verse] ?? -1)
                return a != b ? a < b : ($0.date, $0.verse) > ($1.date, $1.verse)
            }
            for bookmark in queue {
                if let lesson = bookmark.lessons.first(where: { isDue($0) && fits($0) }) {
                    return ShownLesson(index: lesson, date: 0, bookmark: bookmark.verse)
                }
            }
        }

        // The list, longest ago first once every lesson has been shown.
        let list = lessons.order.enumerated()
            .sorted { (lastShown[$0.element] ?? -1, $0.offset) < (lastShown[$1.element] ?? -1, $1.offset) }
            .map(\.element)
        let due = list.filter(isDue)
        // Only alike lessons can be left at the very end of a round: start the next round early instead.
        return (due.first(where: fits) ?? list.first { !recent.contains($0) && fits($0) } ?? list.first)
            .map { ShownLesson(index: $0, date: 0, bookmark: nil) }
    }
}
