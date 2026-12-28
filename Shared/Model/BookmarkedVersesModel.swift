import Foundation
import Algorithms

/// The user's bookmarked verses: sorted global verse indices, each with the time it was added.
struct BookmarkedVersesModel {
    private var bookmarkedVerseIndices: [Int] = []
    private var indexToTimestamp: [Int: TimeInterval] = [:]
    private let userDefaultsKey = DefaultsKeys.savedVerses
    private let userDefaultsKeyV2 = DefaultsKeys.savedVersesV2

    /// An empty list, not backed by saved data.
    init() { }

    static func loadSaved() -> BookmarkedVersesModel {
        var model = BookmarkedVersesModel()
        model.getData()
        return model
    }

    var isEmpty: Bool {
        bookmarkedVerseIndices.isEmpty
    }

    var allIndices: [Int] {
        bookmarkedVerseIndices
    }

    private mutating func getData() {
        if let data = SharedDefaults.defaults.data(forKey: userDefaultsKeyV2),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            var indices: [Int] = []
            var tsMap: [Int: TimeInterval] = [:]
            for obj in arr {
                if let idx = obj["index"] as? Int {
                    indices.append(idx)
                    if let ts = obj["ts"] as? TimeInterval { tsMap[idx] = ts }
                }
            }
            bookmarkedVerseIndices = indices
            indexToTimestamp = tsMap
            return
        }
        if let array = SharedDefaults.defaults.array(forKey: userDefaultsKey) as? [Int] {
            bookmarkedVerseIndices = array
            let now = Date().timeIntervalSince1970
            for idx in array { indexToTimestamp[idx] = now }
        }
    }

    func markBookmarked(allVerses: [Verse]) -> [Verse] {
        var modifiedVerses = allVerses
        for index in bookmarkedVerseIndices where modifiedVerses.indices.contains(index) {
            modifiedVerses[index].bookmarked = true
        }
        return modifiedVerses
    }

    /// Adds in sorted order. Re-adding keeps the original timestamp.
    mutating func add(globalIndex: Int) {
        guard !bookmarkedVerseIndices.contains(globalIndex) else { return }
        let insertPos = bookmarkedVerseIndices.partitioningIndex { $0 >= globalIndex }
        bookmarkedVerseIndices.insert(globalIndex, at: insertPos)
        indexToTimestamp[globalIndex] = Date().timeIntervalSince1970
    }

    mutating func remove(globalIndex: Int) {
        bookmarkedVerseIndices.removeAll { $0 == globalIndex }
        indexToTimestamp.removeValue(forKey: globalIndex)
    }

    func persistData() {
        SharedDefaults.defaults.setValue(bookmarkedVerseIndices, forKey: userDefaultsKey)
        let v2: [[String: Any]] = bookmarkedVerseIndices.map {
            ["index": $0, "ts": indexToTimestamp[$0] ?? Date().timeIntervalSince1970]
        }
        if let data = try? JSONSerialization.data(withJSONObject: v2) {
            SharedDefaults.defaults.set(data, forKey: userDefaultsKeyV2)
        }
    }
}

/// A lesson saved from its explanation. Kept by its text rather than its index, which changes with the lessons.
struct SavedLesson: Codable, Equatable {
    let lesson: String
    let chapter: Int, start: Int, end: Int
    var ts: TimeInterval = Date().timeIntervalSince1970

    init(lesson: String, passage: UnitRange) {
        (self.lesson, chapter, start, end) = (lesson, passage.chapter, passage.start, passage.end)
    }

    var passage: UnitRange { UnitRange(chapter: chapter, start: start, end: end) }
    /// Global index of the passage's first verse.
    var firstVerse: Int { VersesInfo.getIndexOfVerse(chapter: chapter, verse: start) }

    static func load(from defaults: UserDefaults = SharedDefaults.defaults) -> [SavedLesson] {
        defaults.data(forKey: DefaultsKeys.savedLessons).flatMap { try? JSONDecoder().decode([SavedLesson].self, from: $0) } ?? []
    }

    static func save(_ lessons: [SavedLesson], to defaults: UserDefaults = SharedDefaults.defaults) {
        if let data = try? JSONEncoder().encode(lessons) { defaults.set(data, forKey: DefaultsKeys.savedLessons) }
    }
}
