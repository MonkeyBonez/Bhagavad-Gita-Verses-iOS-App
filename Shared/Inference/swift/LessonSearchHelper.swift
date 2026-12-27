import Foundation

public struct LessonResult {
    public let id: Int32
    public let text: String
    public let cosine: Float
    public let ce: Float?
}

public final class LessonSearchHelper {
    private let tokenizer: RetrieverWordPieceTokenizer
    private let embedder: E5RetrieverEmbedder
    private let index: LessonEmbeddingIndex
    private let pairTokenizer: PairWordPieceTokenizer
    private let reranker: MiniLMReranker

    /// Vectors of texts already ranked once.
    private var vectors: [String: [Float]] = [:]

    public init?() {
        guard let tok = RetrieverWordPieceTokenizer(), let emb = E5RetrieverEmbedder(), let idx = LessonEmbeddingIndex(), let pt = PairWordPieceTokenizer(), let rr = MiniLMReranker() else { return nil }
        tokenizer = tok; embedder = emb; index = idx; pairTokenizer = pt; reranker = rr
    }

    /// Indices of `passages`, closest in meaning to `text` first. Empty if the model fails.
    func rank(_ passages: [String], for text: String) -> [Int] {
        guard let query = embed(text, prefix: "query: ") else { return [] }
        let scores = passages.map { passage -> Float in
            guard let vector = vectors[passage] ?? embed(passage, prefix: "passage: ") else { return -1 }
            vectors[passage] = vector
            return zip(query, vector).reduce(0) { $0 + $1.0 * $1.1 }
        }
        return passages.indices.sorted { scores[$0] > scores[$1] }
    }

    /// The same order, judged by the slower cross-encoder.
    func rerank(_ passages: [String], for text: String) -> [Int] {
        let scores = reranker.scoreBatch(query: text, passages: passages, tokenizer: pairTokenizer, maxLen: 160, maxQuery: 48)
        guard scores.count == passages.count, scores.allSatisfy({ $0.isFinite && abs($0) < 1e6 }) else { return [] }
        return passages.indices.sorted { scores[$0] > scores[$1] }
    }

    private func embed(_ text: String, prefix: String) -> [Float]? {
        let encoded = tokenizer.encode(text, maxLen: 128, prefix: prefix)
        return embedder.embed(inputIds: encoded.ids, attentionMask: encoded.mask)
    }

    public func search(text: String, topK: Int = 10, retrieveTopK: Int = 20, doRerank: Bool = true) -> [LessonResult] {
        let enc = tokenizer.encode(text, maxLen: 128, prefix: "query: ")
        guard let q = embedder.embed(inputIds: enc.ids, attentionMask: enc.mask) else { return [] }
        let retrN = max(topK, retrieveTopK)
        var hits = index.topK(query: q, k: retrN).map { (row, cos) in (row, cos, nil as Float?) }
        if doRerank {
            // Rows come from `index.topK` on this same index, so they always resolve; the
            // empty-string default just keeps this array positionally aligned with `hits`,
            // which `ceScores[i]` below depends on.
            let passages = hits.map { index.text(forIndex: $0.0) ?? "" }
            let ceScores = reranker.scoreBatch(query: text, passages: passages, tokenizer: pairTokenizer, maxLen: 160, maxQuery: 48)
            for i in 0..<hits.count {
                let s = ceScores[i]
                if s.isFinite && abs(s) < 1e6 {
                    hits[i].2 = s
                } else {
                    hits[i].2 = nil
                }
            }
            hits.sort { ($0.2 ?? -Float.greatestFiniteMagnitude) > ($1.2 ?? -Float.greatestFiniteMagnitude) }
        }
        let trimmed = hits.prefix(topK)
        return trimmed.compactMap { t in
            guard let id = index.id(forIndex: t.0), let text = index.text(forIndex: t.0) else { return nil }
            return LessonResult(id: id, text: text, cosine: t.1, ce: t.2)
        }
    }
}
