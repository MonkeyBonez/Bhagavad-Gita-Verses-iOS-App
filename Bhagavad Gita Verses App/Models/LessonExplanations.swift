import Foundation

/// What a reader came to the guidance flow for. Raw values are the keys in `lesson_explanations.json`.
enum GuidanceNeed: String, CaseIterable {
    case worry, grief, low, anger, conflict, guilt, worth, tired, lost, alone, restless, good
}

/// Explanations written ahead of time (`utils/lesson_regen_v2/build_explanations.py`). Nothing
/// here is generated on the device: the app only chooses which prewritten text to show.
///
/// Keyed by lesson text, so a reworded lesson falls back to its `why` instead of showing an
/// explanation that was written for a different line.
struct LessonExplanations: Decodable {
    struct Entry: Decodable {
        let explanation: String
        /// Need → a sentence or two tying this lesson to it. Only the needs the lesson serves well.
        let connections: [String: String]
    }

    static let shared = loadBundled()

    let openers: [String: String]
    let lessons: [String: Entry]

    /// The lesson explained on its own (weekly flow).
    func explanation(lesson: String, why: String?) -> String? {
        lessons[lesson]?.explanation ?? why
    }

    /// The sentence tying a lesson to what the reader came for (guidance flow). A lesson with no
    /// line for that need gets an opener that is true of any lesson.
    func connection(lesson: String, need: GuidanceNeed) -> String? {
        lessons[lesson]?.connections[need.rawValue] ?? openers[need.rawValue]
    }

    private static func loadBundled() -> LessonExplanations {
        guard let url = Bundle.main.url(forResource: "lesson_explanations", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LessonExplanations.self, from: data) else {
            assertionFailure("lesson_explanations.json is missing or unreadable")
            return LessonExplanations(openers: [:], lessons: [:])
        }
        return decoded
    }
}

/// Everything the explanation sheet shows for one lesson.
struct LessonExplanation: Identifiable, Equatable {
    let id = UUID()
    let reference: String
    let lesson: String
    /// Guidance flow only: how the lesson meets what the reader came with.
    let connection: String?
    let body: String

    /// Nil when the verse belongs to no lesson, or its lesson has no explanation.
    init?(lesson: String?, why: String?, reference: String, need: GuidanceNeed?,
          source: LessonExplanations = .shared) {
        guard let lesson, let body = source.explanation(lesson: lesson, why: why) else { return nil }
        self.reference = reference
        self.lesson = lesson
        self.body = body
        self.connection = need.flatMap { source.connection(lesson: lesson, need: $0) }
    }
}
