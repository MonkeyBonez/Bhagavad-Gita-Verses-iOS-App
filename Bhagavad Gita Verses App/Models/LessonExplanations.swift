import Foundation

/// What a reader came to the guidance flow for. Raw values are the keys in `lesson_explanations.json`.
enum GuidanceNeed: String, CaseIterable {
    case worry, grief, low, anger, conflict, guilt, worth, tired, lost, alone, restless, good
}

/// Explanations written ahead of time (`utils/lesson_regen_v2/build_explanations.py`). Nothing
/// here is generated on the device: the app only chooses which prewritten text to show.
///
/// Keyed by lesson text, so a reworded lesson shows nothing instead of an explanation that was
/// written for a different line. The tests check that every shipped lesson has one.
struct LessonExplanations: Decodable {
    /// One passage explained.
    struct Entry: Decodable {
        let explanation: String
        /// Need → a sentence or two tying this lesson to it. Only the needs the lesson serves well.
        let connections: [String: String]
        /// Notes no longer shown. They only help the search find the lesson.
        let hidden: [String: String]
    }

    struct Lesson: Decodable {
        let main: Entry
        /// The lesson's other passages, by verse range ("4:19-21").
        let also: [String: Entry]

        private enum Keys: String, CodingKey { case also }

        init(main: Entry, also: [String: Entry] = [:]) { self.main = main; self.also = also }

        init(from decoder: Decoder) throws {
            main = try Entry(from: decoder)
            also = try decoder.container(keyedBy: Keys.self).decodeIfPresent([String: Entry].self, forKey: .also) ?? [:]
        }
    }

    static let shared = loadBundled()

    let lessons: [String: Lesson]

    func entry(lesson: String, passage: UnitRange) -> Entry? {
        lessons[lesson].map { $0.also[passage.key] ?? $0.main }
    }

    private static func loadBundled() -> LessonExplanations {
        guard let url = Bundle.main.url(forResource: "lesson_explanations", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LessonExplanations.self, from: data) else {
            assertionFailure("lesson_explanations.json is missing or unreadable")
            return LessonExplanations(lessons: [:])
        }
        return decoded
    }
}

/// Everything the explanation page shows for one lesson.
struct LessonExplanation: Identifiable, Equatable {
    let id = UUID()
    let reference: String
    let lesson: String
    /// Guidance flow only: how the lesson meets what the reader came with. Nil where the
    /// explanation says enough on its own.
    let connection: String?
    let body: String

    /// Leaves out `connection`, which is about what the reader said they were feeling.
    var shareText: String {
        "\(lesson)\n\(VersesInfo.author) \(reference)\n\n\(body)\n\nSee more at: \(DeeplinkScheme.trackedAppStoreURL)"
    }

    init?(lesson: String?, passage: UnitRange, need: GuidanceNeed?, source: LessonExplanations = .shared) {
        guard let lesson, let entry = source.entry(lesson: lesson, passage: passage) else { return nil }
        self.reference = passage.reference
        self.lesson = lesson
        self.body = entry.explanation
        self.connection = need.flatMap { entry.connections[$0.rawValue] }
    }
}
