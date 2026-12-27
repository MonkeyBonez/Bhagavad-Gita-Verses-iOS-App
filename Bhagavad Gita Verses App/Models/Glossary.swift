import Foundation

/// One tappable word: its card, and the forms of it that appear in the app's text.
struct GlossaryTerm: Decodable, Identifiable, Equatable {
    let id: String
    let title: String
    let definition: String
    let sanskrit: [String]
    let english: [String]
    /// A person or god rather than an idea. Marked only when ideas leave room.
    var isName: Bool = false

    /// The term titled with the word that was tapped: "Kesava", or "O son of Kunti" → "Son of Kunti".
    func shown(for word: String) -> GlossaryTerm {
        let name = word.hasPrefix("O ") ? String(word.dropFirst(2)) : word
        return GlossaryTerm(id: id, title: name.prefix(1).uppercased() + name.dropFirst(), definition: definition,
                            sanskrit: sanskrit, english: english, isName: isName)
    }
}

/// A place in a text where a term is marked.
struct GlossaryMark: Equatable {
    let term: GlossaryTerm
    let range: Range<String.Index>
}

/// Picks which words of a lesson get a definition. `glossary.json` is built by
/// `utils/glossary/build_glossary.py`.
struct Glossary {
    static let maxPerLesson = 2
    static let shared = Glossary(terms: loadBundled())

    let terms: [GlossaryTerm]
    private let patterns: [(term: Int, sanskrit: Bool, regex: NSRegularExpression)]

    init(terms: [GlossaryTerm]) {
        self.terms = terms
        patterns = terms.enumerated().flatMap { index, term in
            [(term.sanskrit, true), (term.english, false)].flatMap { forms, sanskrit in
                forms.compactMap { form -> (Int, Bool, NSRegularExpression)? in
                    // A capitalised form is a technical sense ("Self", "Nature") and must match exactly.
                    // Hyphens count as part of a word, so "Self" doesn't match in "Self-realisation".
                    let options: NSRegularExpression.Options = form.first?.isUppercase == true ? [] : .caseInsensitive
                    let pattern = "(?<![\\w-])" + NSRegularExpression.escapedPattern(for: form) + "(?![\\w-])"
                    return (try? NSRegularExpression(pattern: pattern, options: options)).map { (index, sanskrit, $0) }
                }
            }
        }
    }

    func term(id: String) -> GlossaryTerm? { terms.first { $0.id == id } }

    /// Terms that are too close to mark together in one lesson.
    private static func family(_ id: String) -> String {
        switch id {
        case "yoga", "karma", "karma-yoga", "karma-yogis": "yoga"
        case "gunas", "sattva", "rajas", "tamas", "sattvic", "rajasic", "tamasic": "gunas"   // each card explains all three
        case "brahman", "brahmic": "brahman"
        case "sannyasa", "sannyasi", "sannyasins": "sannyasa"
        case "sankhya", "sankhyas": "sankhya"
        default: id
        }
    }

    /// Marks for a lesson, given its texts in reading order: the first occurrence of at most
    /// `maxPerLesson` terms across all of them. Sanskrit words come before English ones, and names last.
    func marks(in texts: [String]) -> [[GlossaryMark]] {
        struct Hit { let term: Int; let sanskrit: Bool; let text: Int; let range: NSRange }
        var hits: [Hit] = []
        for (textIndex, text) in texts.enumerated() {
            let ns = text as NSString
            for p in patterns {
                for m in p.regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                    if Self.isExplainedInline(ns, after: m.range, sanskrit: p.sanskrit) { continue }
                    hits.append(Hit(term: p.term, sanskrit: p.sanskrit, text: textIndex, range: m.range))
                }
            }
        }
        // Where forms overlap ("karma yoga" and "yoga"), the longest wins.
        hits = hits.filter { hit in
            !hits.contains {
                $0.text == hit.text && $0.range.length > hit.range.length &&
                    NSIntersectionRange($0.range, hit.range).length > 0
            }
        }
        hits.sort {
            let names = (terms[$0.term].isName, terms[$1.term].isName)
            if names.0 != names.1 { return names.1 }
            if $0.sanskrit != $1.sanskrit { return $0.sanskrit }
            return ($0.text, $0.range.location) < ($1.text, $1.range.location)
        }

        var chosen: [Hit] = []
        var families = Set<String>()
        for hit in hits where chosen.count < Self.maxPerLesson {
            let id = terms[hit.term].id
            if families.insert(Self.family(id)).inserted { chosen.append(hit) }
        }

        var result = texts.map { _ in [GlossaryMark]() }
        for hit in chosen {
            guard let range = Range(hit.range, in: texts[hit.text]) else { continue }
            result[hit.text].append(GlossaryMark(term: terms[hit.term], range: range))
        }
        return result.map { $0.sorted { $0.range.lowerBound < $1.range.lowerBound } }
    }

    /// The text already gives the meaning: "Samadhi (superconscious state)", "Kutastha—the unchanging—",
    /// "the pairs of opposites known as pleasure and pain".
    private static func isExplainedInline(_ text: NSString, after range: NSRange, sanskrit: Bool) -> Bool {
        let rest = text.substring(from: range.location + range.length)
        return rest.hasPrefix(" known as ") || sanskrit && (rest.hasPrefix(" (") || rest.hasPrefix("—"))
    }

    private static func loadBundled() -> [GlossaryTerm] {
        guard let url = Bundle.main.url(forResource: "glossary", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let terms = try? JSONDecoder().decode([GlossaryTerm].self, from: data) else {
            assertionFailure("glossary.json is missing or unreadable")
            return []
        }
        return terms
    }
}
