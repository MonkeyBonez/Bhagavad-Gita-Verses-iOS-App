import Foundation

/// The V2 per-lesson `context` (pre-reading scene-setter) and `why` (verses→lesson bridge),
/// loaded from the bundled `lessons_context.json`. Rows are emitted by
/// `generate_assets_from_final_v2.py` in the same cluster_id-sorted order as
/// `lessons_meta.json`, so a lesson index addresses both files identically.
///
/// The explanation surface feeds `why` to the on-device model so it explains *this* lesson's
/// actual reasoning instead of paraphrasing a bare one-liner. Accessors are bounds-checked:
/// lesson "ids" are array positions, so a stale or partially synced asset must degrade to
/// nil rather than trap.
public final class LessonContextIndex {
    public struct Entry: Codable {
        public let cluster_id: Int
        public let context: String
        public let why: String
    }

    private let entries: [Entry]

    public init?(bundle: Bundle = .main) {
        // Same probe order as LessonTextsIndex: Xcode may preserve the subdirectory or
        // flatten the resource to the bundle root (the trailing nil candidate).
        func find(_ name: String, _ ext: String) -> URL? {
            let candidates = [
                "Inference/ModelAssets",
                "Shared/Inference/Retriever/Index",
                "Shared/Inference/retriever/Index",
                "inference/Retriever/Index",
                "inference/retriever/Index",
                nil
            ]
            for sub in candidates {
                if let sub = sub, let url = bundle.url(forResource: name, withExtension: ext, subdirectory: sub) {
                    return url
                }
                if sub == nil, let url = bundle.url(forResource: name, withExtension: ext) {
                    return url
                }
            }
            return nil
        }
        guard let url = find("lessons_context", "json") else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            self.entries = try JSONDecoder().decode([Entry].self, from: data)
        } catch {
            return nil
        }
    }

    public func context(forIndex i: Int) -> String? {
        guard entries.indices.contains(i) else { return nil }
        let value = entries[i].context
        return value.isEmpty ? nil : value
    }

    public func why(forIndex i: Int) -> String? {
        guard entries.indices.contains(i) else { return nil }
        let value = entries[i].why
        return value.isEmpty ? nil : value
    }

    public var count: Int { entries.count }
}
