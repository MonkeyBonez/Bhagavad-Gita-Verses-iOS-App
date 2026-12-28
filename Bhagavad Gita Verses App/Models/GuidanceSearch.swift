import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// What the reader told the app.
enum GuidanceRequest {
    /// The three rings of the emotion wheel.
    case feeling(root: String, mid: String, leaf: String)
    /// An emotion from the color picker.
    case color(String)
    case typed(String)
}

/// The lesson a search chose, the passage of it to open, and the need it was chosen for.
struct GuidanceMatch: Equatable {
    let lessonIndex: Int
    let passage: UnitRange
    var need: GuidanceNeed?
}

/// Lessons picked by hand for every feeling, best first (`utils/lesson_regen_v2/build_v4_assets.py`).
struct FeelingLessons: Decodable {
    /// How many lessons the set had when this was made. The indices mean nothing for another set.
    let count: Int
    /// Keyed "Sad > Lonely > Isolated".
    let wheel: [String: [Int]]
    let color: [String: [Int]]

    static let shared: FeelingLessons = {
        guard let url = Bundle.main.url(forResource: "feeling_lessons", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let map = try? JSONDecoder().decode(FeelingLessons.self, from: data), map.count == LessonCatalog.count else {
            assertionFailure("feeling_lessons.json is missing or belongs to another lesson set")
            return FeelingLessons(count: 0, wheel: [:], color: [:])
        }
        return map
    }()

    func lessons(for request: GuidanceRequest) -> [Int] {
        switch request {
        case let .feeling(root, mid, leaf): wheel["\(root) > \(mid) > \(leaf)"] ?? []
        case let .color(emotion): color[emotion] ?? []
        case .typed: []
        }
    }
}

/// Finds a passage for a feeling or situation. Works out what the reader needs first, then chooses
/// among the lessons that have a note written for that need.
///
/// - Emotion wheel and color picker: lessons picked by hand for each feeling.
/// - Typed text: E5 shortlists the notes for the need, then Apple Intelligence picks three, or the
///   MiniLM cross-encoder where Apple's model isn't available. If no need can be made out, E5 and
///   MiniLM search every lesson.
///
/// One of the best three is then opened at random, weighted toward the first.
@MainActor
@Observable
final class GuidanceSearch {
    @ObservationIgnored private var helper: LessonSearchHelper?
    /// Not chosen twice in a row when there is another.
    @ObservationIgnored private var lastLesson: Int?

    nonisolated private static let topK = 3
    private static let retrieveTopK = 10
    private static let shortlist = 12

    /// A note written for one need, for one passage of a lesson. Some are only searched, never shown.
    struct Note: Equatable {
        let match: GuidanceMatch
        let text: String
    }

    /// A matching lesson, or nil if the search couldn't run.
    func find(_ request: GuidanceRequest) async -> GuidanceMatch? {
        let match: GuidanceMatch?
        switch request {
        case let .feeling(root, mid, leaf):
            match = choose(FeelingLessons.shared.lessons(for: request),
                           need: GuidanceNeedSorter.need(root: root, mid: mid, leaf: leaf))
        case let .color(emotion):
            match = choose(FeelingLessons.shared.lessons(for: request), need: GuidanceNeedSorter.need(emotion: emotion))
        case let .typed(text):
            match = await findTyped(text)
        }
        lastLesson = match?.lessonIndex
        return match
    }

    private func findTyped(_ text: String) async -> GuidanceMatch? {
        guard let need = await GuidanceNeedSorter.need(for: text) else {
            // The leading "query" is on top of the "query: " prefix the tokenizer adds. A blind
            // comparison (Dec 2026) found results with and without it equally good, so it stays.
            let results = await withModels {
                $0.search(text: "query " + text, topK: Self.topK, retrieveTopK: Self.retrieveTopK)
            } ?? []
            return choose(results.map { Int($0.id) }, need: nil)
        }
        let notes = Self.notes(for: need)
        let order = await withModels { $0.rank(notes.map(\.text), for: text) } ?? []
        var ranked = Self.firstPerLesson(order.map { notes[$0] })
        guard !ranked.isEmpty else { return notes.randomElement()?.match }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let best = await Self.applePicks(for: text, from: Array(ranked.prefix(Self.shortlist)))
            if !best.isEmpty { return pick(best.map(\.match)) }
        }
        #endif
        let passages = ranked.map { "\(LessonCatalog.lesson(at: $0.match.lessonIndex) ?? "") \($0.text)" }
        let reranked = await withModels { $0.rerank(passages, for: text) } ?? []
        if !reranked.isEmpty { ranked = reranked.map { ranked[$0] } }
        return pick(ranked.prefix(Self.topK).map(\.match))
    }

    /// Runs the CoreML models off the main thread. The first use also loads them.
    private func withModels<T>(_ work: @escaping (LessonSearchHelper) -> T) async -> T? {
        let existing = helper
        let (loaded, result) = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let helper = existing ?? LessonSearchHelper()
                continuation.resume(returning: (helper, helper.map(work)))
            }
        }
        helper = loaded
        return result
    }

    // MARK: Choosing

    private func choose(_ lessons: [Int], need: GuidanceNeed?) -> GuidanceMatch? {
        pick(lessons.compactMap { Self.match(lesson: $0, need: need) })
    }

    private func pick(_ matches: [GuidanceMatch]) -> GuidanceMatch? {
        let fresh = matches.filter { $0.lessonIndex != lastLesson }
        let matches = fresh.isEmpty ? matches : fresh
        guard !matches.isEmpty else { return nil }
        return matches[LessonNavigationHelper.pickWeightedTopIndex(count: matches.count)]
    }

    /// A lesson can have several passages. One with a note for the need comes before the others.
    static func match(lesson: Int, need: GuidanceNeed?) -> GuidanceMatch? {
        let passages = LessonCatalog.passages(at: lesson)
        let noted = passages.filter { note(lesson: lesson, passage: $0, need: need) != nil }
        return (noted.isEmpty ? passages : noted).randomElement().map {
            GuidanceMatch(lessonIndex: lesson, passage: $0, need: need)
        }
    }

    static func notes(for need: GuidanceNeed) -> [Note] {
        (0..<LessonCatalog.count).flatMap { lesson in
            LessonCatalog.passages(at: lesson).compactMap { passage in
                note(lesson: lesson, passage: passage, need: need).map {
                    Note(match: GuidanceMatch(lessonIndex: lesson, passage: passage, need: need), text: $0)
                }
            }
        }
    }

    private static func note(lesson: Int, passage: UnitRange, need: GuidanceNeed?) -> String? {
        guard let need, let text = LessonCatalog.lesson(at: lesson) else { return nil }
        let entry = LessonExplanations.shared.entry(lesson: text, passage: passage)
        return entry?.connections[need.rawValue] ?? entry?.hidden[need.rawValue]
    }

    static func firstPerLesson(_ notes: [Note]) -> [Note] {
        var seen = Set<Int>()
        return notes.filter { seen.insert($0.match.lessonIndex).inserted }
    }

    // MARK: Apple Intelligence

    /// The numbers in a reply that point at one of `count` notes, as indices, without repeats.
    nonisolated static func picks(in reply: String, count: Int) -> [Int] {
        var seen = Set<Int>()
        return reply.split { !$0.isNumber }.compactMap { Int($0) }
            .filter { $0 >= 1 && $0 <= count && seen.insert($0).inserted }
            .prefix(topK).map { $0 - 1 }
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func applePicks(for text: String, from notes: [Note]) async -> [Note] {
        // Plain-text replies can use the permissive guardrails; the default ones refuse ordinary
        // messages about grief and family. The reply is three numbers and is never shown.
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        guard case .available = model.availability else { return [] }
        let session = LanguageModelSession(model: model, instructions: """
            You match a person's situation to notes from a library. Choose the three notes that speak most directly to
            what this person is going through. Match the meaning, not shared words. Avoid any that would sound
            like blame. Reply with three note numbers only, best first, separated by commas.
            """)
        let list = notes.enumerated().map {
            "\($0.offset + 1). \(LessonCatalog.lesson(at: $0.element.match.lessonIndex) ?? "") \($0.element.text)"
        }.joined(separator: "\n")
        let reply = try? await session.respond(to: "Notes:\n\(list)\n\nThe person wrote: \(text)\nThree note numbers:",
                                               options: GenerationOptions(sampling: .greedy)).content
        return picks(in: reply ?? "", count: notes.count).map { notes[$0] }
    }
    #endif
}
