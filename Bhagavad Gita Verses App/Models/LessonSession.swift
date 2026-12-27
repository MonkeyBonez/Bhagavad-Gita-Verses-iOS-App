import Foundation

/// A lesson being read, from the verse the reader landed on to the end of the lesson's verses.
/// The page after its last verse is the explanation.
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

/// Two versions of the end of a lesson, to compare on the phone. Only test builds can switch.
enum LessonEnding: String, CaseIterable {
    /// The explanation is the next page.
    case page
    /// The last verse stays put while the explanation rises over it, as far as the reader swipes.
    case sheet
}
