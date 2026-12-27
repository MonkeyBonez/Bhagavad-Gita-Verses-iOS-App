import Foundation

/// A lesson being read, from the verse the reader landed on to the end of the lesson's verses.
/// Pulling (or tapping) forward on the last verse finishes it; the page stays where it is.
struct LessonSession: Equatable {
    let lessonIndex: Int
    /// Global verse indices still to read.
    let verses: ClosedRange<Int>
    /// Set in the guidance flow once the reader's need is known.
    var need: GuidanceNeed?
    var isFinished = false

    /// How far past the last verse, in pages, counts as finishing. The scroll view resists there,
    /// so this is a drag of about a sixth of the screen.
    static let finishPull = 0.08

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
    /// first verse, part of a step partway through a swipe. Pulling past the last verse fills the
    /// last step.
    func progress(at position: Double) -> Double {
        if isFinished { return 1 }
        let read = min(max(position - Double(verses.lowerBound), 0), Double(verses.count - 1))
        let pull = min(max((position - Double(verses.upperBound)) / Self.finishPull, 0), 1)
        return (read + pull) / Double(verses.count)
    }

    /// Whether letting go at this scroll position finishes the lesson.
    func isFinishing(at position: Double) -> Bool {
        !isFinished && position >= Double(verses.upperBound) + Self.finishPull
    }
}
