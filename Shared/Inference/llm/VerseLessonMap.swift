import Foundation

/// Looks up the app's mapped one-line lesson for a specific verse, from the bundled
/// `verse_to_lesson.json` ("ch:vs" → lesson index) + `lessons_meta.json` (index → text) —
/// the same assets the weekly heuristic and retriever already ship. Loaded once, cached.
///
/// This lets the explanation surface ground itself in the lesson instead of receiving `lesson: nil`.
/// `lessons_context.json` adds the V2 per-lesson `context`/`why` at the same index.
enum VerseLessonMap {
    private static let store: (map: [String: Int], lessons: LessonTextsIndex?, contexts: LessonContextIndex?) = {
        var map: [String: Int] = [:]
        if let url = Bundle.main.url(forResource: "verse_to_lesson", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Int] {
            map = parsed
        }
        let lessons = LessonTextsIndex()
        // Misalignment defense: a partially synced context file would attach the wrong
        // reasoning to a lesson, which is worse than shipping none. Drop it unless the row
        // counts agree — the assets are generated in lockstep, so a mismatch means a bad sync.
        var contexts = LessonContextIndex()
        if let c = contexts, let l = lessons, c.count != l.count { contexts = nil }
        return (map, lessons, contexts)
    }()

    static func index(chapter: Int, verse: Int) -> Int? {
        store.map["\(chapter):\(verse)"]
    }

    static func lesson(chapter: Int, verse: Int) -> String? {
        guard let idx = index(chapter: chapter, verse: verse) else { return nil }
        return store.lessons?.text(forIndex: idx)   // bounds-checked accessor
    }

    static func lesson(at index: Int) -> String? { store.lessons?.text(forIndex: index) }

    static func why(at index: Int) -> String? { store.contexts?.why(forIndex: index) }

    private static let units = LessonUnitsIndex()

    /// The verse ranges of a lesson.
    static func units(at index: Int) -> [UnitRange] { units?.units(forEmbeddingIndex: index) ?? [] }

    /// The V2 scene-setter for this verse's lesson, if shipped.
    static func lessonContext(chapter: Int, verse: Int) -> String? {
        guard let idx = index(chapter: chapter, verse: verse) else { return nil }
        return store.contexts?.context(forIndex: idx)
    }

    /// The V2 verses→lesson bridge for this verse's lesson, if shipped.
    static func lessonWhy(chapter: Int, verse: Int) -> String? {
        guard let idx = index(chapter: chapter, verse: verse) else { return nil }
        return store.contexts?.why(forIndex: idx)
    }
}
