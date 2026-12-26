import Foundation

/// Finds a verse for a feeling or situation: lesson search, then a weighted pick from the best
/// matches, then one of that lesson's verse ranges.
@MainActor
@Observable
final class GuidanceSearch {
    private(set) var isSearching = false
    @ObservationIgnored private var helper: LessonSearchHelper?
    @ObservationIgnored private lazy var unitsIndex = LessonUnitsIndex()

    private static let topK = 3
    private static let retrieveTopK = 10

    /// The global index of a matching verse, or nil if the search couldn't run.
    func findVerse(for text: String) async -> Int? {
        isSearching = true
        defer { isSearching = false }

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
        return LessonNavigationHelper.globalIndex(forChapter: target.chapter, verse: target.verse)
    }
}
