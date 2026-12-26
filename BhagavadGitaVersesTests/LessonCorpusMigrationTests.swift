import Testing
import Foundation
@testable import Bhagavad_Gita_Verses

/// The corpus reset is the only thing standing between a lesson-set replacement and months of
/// silently wrong "don't repeat" filtering, so its once-only behavior and its narrow blast
/// radius are both pinned here.
struct LessonCorpusMigrationTests {

    /// A clean, isolated defaults suite per call.
    private func cleanDefaults() -> UserDefaults {
        let name = "LessonCorpusMigrationTests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private func history(_ entries: [(index: Int, ts: TimeInterval)]) -> Data {
        try! JSONSerialization.data(withJSONObject: entries.map { ["index": $0.index, "ts": $0.ts] })
    }

    private func decodeHistoryIndices(_ data: Data?) -> [Int]? {
        guard let data,
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        return arr.compactMap { $0["index"] as? Int }
    }

    @Test func resetClearsHistoryAndStampsVersionWhenMarkerMissing() {
        let d = cleanDefaults()
        d.set(history([(index: 300, ts: Date().timeIntervalSince1970)]), forKey: DefaultsKeys.weeklyShownHistory)

        LessonCorpusMigration.resetStaleLessonStateIfNeeded(defaults: d)

        // Present but empty — NOT absent. AppGroupMigration copies the key when it's missing,
        // which would resurrect the stale indices this reset exists to remove.
        let stored = d.data(forKey: DefaultsKeys.weeklyShownHistory)
        #expect(stored != nil)
        #expect(decodeHistoryIndices(stored) == [])
        #expect(d.string(forKey: DefaultsKeys.lessonCorpusVersion) == LessonCorpusMigration.currentVersion)
    }

    @Test func resetFiresExactlyOnce() {
        let d = cleanDefaults()
        d.set(history([(index: 300, ts: Date().timeIntervalSince1970)]), forKey: DefaultsKeys.weeklyShownHistory)
        LessonCorpusMigration.resetStaleLessonStateIfNeeded(defaults: d)

        // History accumulated *after* the reset belongs to the new corpus and must survive.
        d.set(history([(index: 5, ts: Date().timeIntervalSince1970)]), forKey: DefaultsKeys.weeklyShownHistory)
        LessonCorpusMigration.resetStaleLessonStateIfNeeded(defaults: d)

        #expect(decodeHistoryIndices(d.data(forKey: DefaultsKeys.weeklyShownHistory)) == [5])
    }

    @Test func resetLeavesVerseSpaceStateUntouched() {
        let d = cleanDefaults()
        d.set([12, 47, 300], forKey: DefaultsKeys.savedVerses)
        let v2 = try! JSONSerialization.data(withJSONObject: [["index": 47, "ts": 1_700_000_000.0]])
        d.set(v2, forKey: DefaultsKeys.savedVersesV2)
        let pickKey = "\(DefaultsKeys.weeklyPickPrefix)1700000000"
        d.set(["lessonIndex": 3, "lessonText": "old text", "chapter": 2, "verse": 47] as [String: Any],
              forKey: pickKey)

        LessonCorpusMigration.resetStaleLessonStateIfNeeded(defaults: d)

        // Bookmarks are verse-keyed — a corpus change can't invalidate them.
        #expect(d.array(forKey: DefaultsKeys.savedVerses) as? [Int] == [12, 47, 300])
        #expect(d.data(forKey: DefaultsKeys.savedVersesV2) == v2)
        // The current week's pick caches its own text and self-prunes; left alone by design.
        #expect(d.dictionary(forKey: pickKey)?["lessonText"] as? String == "old text")
    }

    /// Regression: the reset writes an empty array precisely so a later App Group migration
    /// pass can't copy stale history back in over it.
    @Test func appGroupMigrationDoesNotResurrectHistoryAfterReset() {
        let source = cleanDefaults()
        let destination = cleanDefaults()
        source.set(history([(index: 300, ts: Date().timeIntervalSince1970)]), forKey: DefaultsKeys.weeklyShownHistory)

        LessonCorpusMigration.resetStaleLessonStateIfNeeded(defaults: destination)
        AppGroupMigration.migrate(from: source, to: destination)

        #expect(decodeHistoryIndices(destination.data(forKey: DefaultsKeys.weeklyShownHistory)) == [])
    }

    /// Guards against regenerating the corpus without bumping the version constant.
    @Test func versionConstantMatchesBundledCorpus() throws {
        let expected = try #require(Int(LessonCorpusMigration.currentVersion.split(separator: "-").last ?? ""))
        let texts = try #require(LessonTextsIndex())
        #expect(texts.count == expected)
    }
}
