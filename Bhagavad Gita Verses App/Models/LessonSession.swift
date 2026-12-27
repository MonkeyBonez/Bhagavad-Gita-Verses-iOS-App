import Foundation

/// A lesson being read, from the verse the reader landed on to the end of the lesson's verses.
/// Turning the page past the last verse finishes it.
struct LessonSession: Equatable {
    let lessonIndex: Int
    /// Global verse indices still to read.
    let verses: ClosedRange<Int>
    /// Set in the guidance flow once the reader's need is known.
    var need: GuidanceNeed?

    init(lessonIndex: Int, verses: ClosedRange<Int>, need: GuidanceNeed? = nil) {
        self.lessonIndex = lessonIndex
        self.verses = verses
        self.need = need
    }

    /// Starts at `verse` and runs to the end of the longest of the lesson's ranges holding it.
    init?(lessonIndex: Int, landingOn verse: Int, units: [UnitRange]) {
        let ranges = units.map { u -> ClosedRange<Int> in
            let start = VersesInfo.getIndexOfVerse(chapter: u.chapter, verse: u.start)
            return start...max(start, start + u.end - u.start)
        }
        guard let range = ranges.filter({ $0.contains(verse) }).max(by: { $0.count < $1.count }) else { return nil }
        self.init(lessonIndex: lessonIndex, verses: verse...range.upperBound)
    }

    /// How much of the lesson has been read, 0 to 1, for a scroll position in pages. Nothing on the
    /// first verse, part of a step partway through a swipe, everything once the last one is turned.
    func progress(at position: Double) -> Double {
        min(max((position - Double(verses.lowerBound)) / Double(verses.count), 0), 1)
    }

    enum Move: Equatable { case reading, finished, left }

    func move(to verse: Int) -> Move {
        if verses.contains(verse) { return .reading }
        return verse == verses.upperBound + 1 ? .finished : .left
    }
}
