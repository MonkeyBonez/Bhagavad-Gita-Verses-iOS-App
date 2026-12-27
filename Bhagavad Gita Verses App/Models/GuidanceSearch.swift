import Foundation
#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable
struct AppleGuidanceRanking {
    var first: Int
    var second: Int
    var third: Int
}
#endif

/// The lesson a search chose, and the verse of it to open.
struct GuidanceMatch: Equatable {
    let verse: Int
    let lessonIndex: Int
}

/// Finds a verse for a feeling or situation: Apple ranks the full catalog when available,
/// otherwise E5 + MiniLM rank a shortlist. A weighted pick selects one of the best lessons.
@MainActor
@Observable
final class GuidanceSearch {
    private(set) var isSearching = false
    @ObservationIgnored private var helper: LessonSearchHelper?
    @ObservationIgnored private lazy var unitsIndex = LessonUnitsIndex()

    private static let topK = 3
    private static let retrieveTopK = 10

    nonisolated static func validAppleIDs(_ ids: [Int], catalogCount: Int) -> Bool {
        catalogCount >= 3 && ids.count == 3 && Set(ids).count == 3 &&
            ids.allSatisfy { (0..<catalogCount).contains($0) }
    }

    static func chooseVerse<Match>(apple: () async -> Match?, fallback: () async -> Match?) async -> Match? {
        if let verse = await apple() { return verse }
        return await fallback()
    }

    /// A matching lesson and verse, or nil if the search couldn't run.
    func findVerse(for text: String) async -> GuidanceMatch? {
        isSearching = true
        defer { isSearching = false }

        return await Self.chooseVerse(apple: {
            #if canImport(FoundationModels)
            if #available(iOS 26.0, *) { return await self.findAppleVerse(for: text) }
            #endif
            return nil
        }, fallback: {
            await self.findMiniLMVerse(for: text)
        })
    }

    private func findMiniLMVerse(for text: String) async -> GuidanceMatch? {
        // The leading "query" is on top of the "query: " prefix the tokenizer adds. It has
        // shipped since the first version; a blind comparison on 24 typed problems (Dec 2026)
        // found results with and without it equally good, so it stays.
        let query = text.hasPrefix("query ") ? text : "query " + text
        let existing = helper
        // First use loads two CoreML models, so that happens off the main thread too.
        let (loaded, results) = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let helper = existing ?? LessonSearchHelper()
                let results = helper?.search(text: query, topK: Self.topK, retrieveTopK: Self.retrieveTopK) ?? []
                continuation.resume(returning: (helper, results))
            }
        }
        helper = loaded

        guard !results.isEmpty else { return nil }
        let chosen = results[LessonNavigationHelper.pickWeightedTopIndex(count: results.count)]
        guard let units = unitsIndex?.units(forEmbeddingIndex: Int(chosen.id)),
              let target = LessonNavigationHelper.pickRandomTarget(from: units) else { return nil }
        return GuidanceMatch(verse: LessonNavigationHelper.globalIndex(forChapter: target.chapter, verse: target.verse),
                             lessonIndex: Int(chosen.id))
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func findAppleVerse(for text: String) async -> GuidanceMatch? {
        guard case .available = SystemLanguageModel.default.availability else { return nil }
        guard let index = LessonTextsIndex(), index.count > 0 else {
            print("GuidanceSearch: lesson catalog unavailable; using MiniLM.")
            return nil
        }
        let candidates = (0..<index.count).compactMap { id in
            index.text(forIndex: id).map { "\(id): \($0)" }
        }
        guard candidates.count == index.count else {
            print("GuidanceSearch: lesson catalog is incomplete; using MiniLM.")
            return nil
        }
        let session = LanguageModelSession(instructions: """
            You are a catalog matching assistant for a curated Bhagavad Gita library.
            Given a user's guidance search, rank supplied lesson IDs by how directly they
            address the request. This is information retrieval, not therapy or crisis support.
            Return three distinct supplied IDs, best first.
            """)
        let prompt = """
            User guidance search: \(text)
            Candidate catalog (ID: text):
            \(candidates.joined(separator: "\n"))
            Choose the three best distinct IDs, in order.
            """
        do {
            let ranking = try await session.respond(to: prompt, generating: AppleGuidanceRanking.self).content
            let ids = [ranking.first, ranking.second, ranking.third]
            guard Self.validAppleIDs(ids, catalogCount: index.count) else {
                print("GuidanceSearch: Apple returned invalid IDs; using MiniLM.")
                return nil
            }
            let chosen = ids[LessonNavigationHelper.pickWeightedTopIndex(count: ids.count)]
            guard let units = unitsIndex?.units(forEmbeddingIndex: chosen),
                  let target = LessonNavigationHelper.pickRandomTarget(from: units) else {
                print("GuidanceSearch: Apple returned an unmapped lesson; using MiniLM.")
                return nil
            }
            let verse = LessonNavigationHelper.globalIndex(forChapter: target.chapter, verse: target.verse)
            return GuidanceMatch(verse: verse, lessonIndex: chosen)
        } catch {
            print("GuidanceSearch: Apple failed; using MiniLM. \(error.localizedDescription)")
            return nil
        }
    }
    #endif
}
