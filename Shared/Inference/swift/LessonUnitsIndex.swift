import Foundation

/// One passage of a lesson.
public struct UnitRange: Decodable, Equatable {
    public let chapter: Int
    public let start: Int
    public let end: Int

    /// "6:10-15", the way the explanations file names a passage.
    var key: String { start == end ? "\(chapter):\(start)" : "\(chapter):\(start)-\(end)" }
    /// "6.10–15", the way the app shows it.
    var reference: String { start == end ? "\(chapter).\(start)" : "\(chapter).\(start)–\(end)" }
}

private struct LessonUnitsEntry: Decodable {
    let old_cluster_id: Int?
    let units: [UnitRange]
}

public final class LessonUnitsIndex {
    private let entries: [LessonUnitsEntry]

    public init?() {
        // Try to locate lesson_units.json in bundle
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "lesson_units", withExtension: "json"),
            Bundle.main.url(forResource: "lesson_units", withExtension: "json", subdirectory: "Shared/Inference/swift"),
            Bundle.main.url(forResource: "lesson_units", withExtension: "json", subdirectory: "Shared/Inference"),
        ]
        guard let url = candidates.compactMap({ $0 }).first else {
            assertionFailure("LessonUnitsIndex: lesson_units.json not found in bundle")
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([LessonUnitsEntry].self, from: data)
            self.entries = decoded
        } catch {
            #if DEBUG
            print("LessonUnitsIndex: failed to load/parse lesson_units.json: \(error)")
            #endif
            return nil
        }
    }

    public var count: Int {
        return entries.count
    }

    public func units(forEmbeddingIndex index: Int) -> [UnitRange] {
        guard index >= 0, index < entries.count else { return [] }
        return entries[index].units
    }

    public func oldClusterId(forEmbeddingIndex index: Int) -> Int? {
        guard index >= 0, index < entries.count else { return nil }
        return entries[index].old_cluster_id
    }
}



