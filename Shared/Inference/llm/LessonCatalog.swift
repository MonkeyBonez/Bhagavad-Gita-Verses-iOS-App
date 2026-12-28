import Foundation

/// The app's lessons by index: their text (`lessons_meta.json`) and passages (`lesson_units.json`).
/// Loaded once.
enum LessonCatalog {
    private static let texts = LessonTextsIndex()
    private static let units = LessonUnitsIndex()

    static var count: Int { texts?.count ?? 0 }

    static func lesson(at index: Int) -> String? { texts?.text(forIndex: index) }

    static func index(of lesson: String) -> Int? { texts?.index(of: lesson) }

    /// Where a lesson is taught. The first passage is the one that reads best on its own, which the
    /// weekly verse opens on.
    static func passages(at index: Int) -> [UnitRange] { units?.units(forEmbeddingIndex: index) ?? [] }
}
