import Foundation

/// A lesson being read, from the first verse of one of its passages to the last.
/// The page after its last verse is the explanation.
struct LessonSession: Equatable {
    let lessonIndex: Int
    let passage: UnitRange
    /// What the reader came to the guidance flow for.
    let need: GuidanceNeed?
    /// Global verse indices.
    let verses: ClosedRange<Int>

    init(lessonIndex: Int, passage: UnitRange, need: GuidanceNeed? = nil) {
        self.lessonIndex = lessonIndex
        self.passage = passage
        self.need = need
        let start = VersesInfo.getIndexOfVerse(chapter: passage.chapter, verse: passage.start)
        verses = start...max(start, start + passage.end - passage.start)
    }

    /// The explanation's place in the pager.
    var explanationPosition: Double { Double(verses.upperBound + 1) }

    /// How much of the lesson has been read, 0 to 1, for a scroll position in pages. Every verse is a
    /// step and so is the explanation. `arrived` fills the first step as the lesson opens.
    func progress(at position: Double, arrived: Double = 1) -> Double {
        let read = min(max(position - Double(verses.lowerBound), 0), Double(verses.count))
        return (read + arrived) / Double(verses.count + 1)
    }

    /// 1 anywhere in the lesson, falling to 0 halfway through the swipe that leaves it.
    func presence(at position: Double) -> Double {
        let outside = max(Double(verses.lowerBound) - position, position - explanationPosition, 0)
        return max(0, 1 - outside * 2)
    }
}
