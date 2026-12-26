import Foundation

// MARK: - Context pack (grounding for the LLM)

/// The scene around a verse, fed to the model so its explanation is grounded in the
/// actual moment of the Gita rather than generic spirituality. This is the "context pack"
/// idea: who is speaking, what is happening, the chapter's theme — the basics a reader needs.
struct VerseSceneContext {
    let chapter: Int
    let verse: Int
    let verseText: String
    /// The app's mapped one-line lesson for this verse, if any.
    let lesson: String?
    /// One-line description of what is happening at this point in the story.
    let scene: String
    /// The chapter's overarching theme.
    let chapterTheme: String
    /// Who is speaking / present in this passage.
    let speakers: String
    /// V2 per-lesson scene-setter (`lessons_context.json`) — richer and lesson-specific,
    /// where `scene` is only per-chapter. Preferred for the prompt's source note.
    let lessonContext: String?
    /// V2 verses→lesson bridge: why this lesson follows from these verses. Grounds the
    /// model in the lesson's actual reasoning instead of letting it invent a connection.
    let lessonWhy: String?
}

/// Supplies the scene context for any chapter. Compact, on-device, no network — enough
/// for the model to place a verse without shipping a commentary corpus.
enum GitaSceneProvider {
    /// The standing cast, so the model never has to guess who is who.
    static let cast = """
    Cast: Arjuna, a warrior prince paralyzed by doubt on a battlefield; Krishna, his \
    charioteer and guide, who delivers the teaching; Sanjaya, who narrates the scene to the \
    blind king Dhritarashtra.
    """

    private static let chapters: [Int: (theme: String, scene: String, speakers: String)] = [
        1:  ("Arjuna's despair", "Facing his own kin across the battlefield, Arjuna loses his nerve and refuses to fight.", "Arjuna to Krishna"),
        2:  ("The nature of the self and steady action", "Krishna begins the core teaching: act without clinging to results.", "Krishna to Arjuna"),
        3:  ("Action as service", "Krishna argues no one can avoid action, so act selflessly.", "Krishna to Arjuna"),
        4:  ("Knowledge behind action", "Krishna explains how wisdom frees action from its grip.", "Krishna to Arjuna"),
        5:  ("Renunciation and action reconciled", "Krishna shows that acting selflessly and renouncing lead to the same peace.", "Krishna to Arjuna"),
        6:  ("Meditation and self-mastery", "Krishna teaches how to steady a restless mind.", "Krishna to Arjuna"),
        7:  ("Knowledge and realization", "Krishna describes how the divine underlies all things.", "Krishna to Arjuna"),
        8:  ("The imperishable and the final moment", "Krishna on what endures and how a life's focus shapes its end.", "Krishna to Arjuna"),
        9:  ("The royal secret of devotion", "Krishna reveals that sincere devotion, however humble, is enough.", "Krishna to Arjuna"),
        10: ("Divine glory in all things", "Krishna names where his presence shows most vividly in the world.", "Krishna to Arjuna"),
        11: ("The cosmic vision", "Krishna reveals his overwhelming universal form; Arjuna is awed and humbled.", "Krishna and Arjuna"),
        12: ("The path of devotion", "Krishna describes the qualities of a steady, good-hearted person.", "Krishna to Arjuna"),
        13: ("The field and its knower", "Krishna distinguishes the body from the awareness that observes it.", "Krishna to Arjuna"),
        14: ("The three forces that drive us", "Krishna maps clarity, restlessness, and inertia as the forces behind behavior.", "Krishna to Arjuna"),
        15: ("The supreme person", "Krishna on cutting attachment and finding what is highest.", "Krishna to Arjuna"),
        16: ("Divine and destructive traits", "Krishna contrasts the qualities that free a person with those that ruin them.", "Krishna to Arjuna"),
        17: ("Faith in three forms", "Krishna shows how temperament shapes what we eat, say, and give.", "Krishna to Arjuna"),
        18: ("Freedom through surrender", "Krishna's closing summation: do your own duty, release the results.", "Krishna to Arjuna"),
    ]

    static func context(chapter: Int, verse: Int, verseText: String, lesson: String?,
                        lessonContext: String? = nil, lessonWhy: String? = nil) -> VerseSceneContext {
        let c = chapters[chapter] ?? ("A teaching from the Gita", "Krishna counsels Arjuna.", "Krishna to Arjuna")
        return VerseSceneContext(chapter: chapter, verse: verse, verseText: verseText,
                                 lesson: lesson, scene: c.scene, chapterTheme: c.theme, speakers: c.speakers,
                                 lessonContext: lessonContext, lessonWhy: lessonWhy)
    }
}

// MARK: - Explainer abstraction

enum ExplainerAvailability: Equatable {
    /// On-device generation works — `explain` streams a model response.
    case available
    /// On-device generation isn't available here (device below the RAM tier, or the bundled
    /// weights weren't fetched into this build). The associated string is a short human-readable
    /// note; the feature still degrades gracefully — `explain` streams the mapped lesson instead
    /// of failing.
    case fallback(String)
}

/// Generates a short, grounded "why does this apply to me?" explanation for a verse.
/// Implementations stream cumulative text so the UI can render it as it arrives.
protocol VerseExplainer {
    var availability: ExplainerAvailability { get }
    func explain(_ context: VerseSceneContext, userSituation: String?) -> AsyncThrowingStream<String, Error>
}

/// Locates the bundled MLX model weights inside the app bundle.
enum BundledExplainerModel {
    /// The folder name shipped as a folder reference in the app target (see `add_bundled_model.rb`).
    static let folderName = "Llama-3.2-3B-Instruct-4bit"

    /// Files that must all be present for the model to load. The weights are checked explicitly:
    /// the small config/tokenizer files can outlive `model.safetensors` (it is the 1.8 GB file
    /// that gets cleaned up), and a folder like that must not count as a usable model.
    static let requiredFiles = ["config.json", "tokenizer.json", "tokenizer_config.json", "model.safetensors"]

    /// The model directory, but only when it is complete, so the factory can degrade to the
    /// stub rather than handing back an explainer that fails on first load.
    static var url: URL? {
        guard let dir = Bundle.main.url(forResource: folderName, withExtension: nil),
              isComplete(dir) else { return nil }
        return dir
    }

    static func isComplete(_ dir: URL) -> Bool {
        requiredFiles.allSatisfy {
            FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).path)
        }
    }
}

/// Picks the on-device explainer for this device via `ExplainerTier`: the bundled MLX
/// Llama-3.2-3B on 6 GB-class devices and up, the stub everywhere else. Returns the MLX backend
/// only when its package is linked *and* the weights were fetched into the bundle — so callers
/// never hold an explainer whose `explain` would throw, and the graceful lesson fallback stays
/// reachable.
enum VerseExplainerFactory {
    static func make() -> VerseExplainer {
        switch ExplainerTier.recommended() {
        case .mlx:
            return mlx()
        case .stub:
            return StubVerseExplainer()
        }
    }

    /// The MLX backend when its package is linked *and* the bundled weights are present;
    /// otherwise the stub.
    private static func mlx() -> VerseExplainer {
        #if canImport(MLXLLM)
        if let url = BundledExplainerModel.url {
            return MLXVerseExplainer.bundled(url)
        }
        #endif
        return StubVerseExplainer()
    }
}

// MARK: - Prompt construction (pure, unit-testable)

/// How the explanation is framed. In the Mac bake-off (utils/Scripts/llm_experiments/),
/// lesson-first produced tighter, on-task output across every model — verse-first tempted
/// small models into retelling the battlefield scene instead of speaking to the reader.
enum ExplanationPromptStyle: String {
    /// The lesson is the subject; the verse is only its (unquoted) source. Default.
    case lesson
    /// The original #5 framing: explain the verse, scene included.
    case verse

    static var current: ExplanationPromptStyle {
        if let raw = SharedDefaults.defaults.string(forKey: DefaultsKeys.explainerPromptStyle),
           let style = ExplanationPromptStyle(rawValue: raw) {
            return style
        }
        return .lesson
    }
}

enum ExplanationPrompt {
    // MARK: Verse-first (original)

    static let instructions = """
    You explain how a single line from the Bhagavad Gita applies to an ordinary person's life today.
    Rules:
    - Be concrete and practical. No preaching, no religious jargon, no "thou".
    - 2–3 short sentences, plain modern English.
    - Ground your explanation in the scene provided (who is speaking, what is happening), but speak to the reader's own life.
    - If the reader shared a situation, connect the verse directly to it.
    """

    static func prompt(_ c: VerseSceneContext, userSituation: String?) -> String {
        var p = """
        \(GitaSceneProvider.cast)

        Chapter \(c.chapter) — \(c.chapterTheme).
        Scene: \(c.scene) (\(c.speakers))
        Verse \(c.chapter):\(c.verse): "\(c.verseText)"
        """
        if let lesson = c.lesson, !lesson.isEmpty {
            p += "\nThe app frames this as: \"\(lesson)\""
        }
        if let s = userSituation?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            p += "\n\nThe reader says: \"\(s)\"\nExplain how this verse speaks to their situation."
        } else {
            p += "\n\nExplain why this verse still matters for someone's everyday life."
        }
        return p
    }

    // MARK: Lesson-first (bake-off Mode B — the #6 "lesson spotlight" framing)

    static let lessonInstructions = """
    You help a reader take in a single life lesson and connect it to what they are going through right now.
    Rules:
    - The lesson is the point. Speak about the lesson and the reader's moment.
    - Be concrete and practical. No preaching, no religious jargon, no "thou".
    - 2–3 short sentences, plain modern English, addressed to "you".
    - Do not retell the scripture's story or name its characters. Do not quote the verse or mention chapter and verse numbers. No sign-off.
    - If a "Why it follows" note is provided, build on that reasoning; do not invent a different bridge to the source.
    """

    /// The lesson is the headline; the verse appears only as a do-not-quote source note so the
    /// model stays grounded without narrating Arjuna and Krishna at the reader. When the corpus
    /// ships a `why` bridge, it goes in right after the headline — that reasoning is what keeps
    /// the explanation tied to *this* lesson instead of drifting into generic advice.
    static func lessonPrompt(_ c: VerseSceneContext, userSituation: String?) -> String {
        let headline = (c.lesson?.isEmpty == false) ? c.lesson! : c.verseText
        var p = "The lesson: \"\(headline)\""
        if let why = c.lessonWhy, !why.isEmpty {
            p += "\nWhy it follows from the source: \"\(why)\""
        }
        // The per-lesson scene-setter beats the per-chapter one when the corpus ships it.
        let sceneNote = (c.lessonContext?.isEmpty == false) ? c.lessonContext! : c.scene
        p += "\n(Source, do not quote or retell: Gita \(c.chapter):\(c.verse), \(c.speakers) — \(sceneNote))"
        if let s = userSituation?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            p += "\n\nThe reader came here feeling / seeking: \"\(s)\""
            p += "\n\nWrite the connection: how this lesson meets their moment, and what it asks of them today."
        } else {
            p += "\n\nWrite the connection: why this lesson matters in an ordinary life today, and what it asks of someone."
        }
        return p
    }

    // MARK: Style-aware entry points (what the backends call)

    static func instructions(for style: ExplanationPromptStyle) -> String {
        style == .lesson ? lessonInstructions : instructions
    }

    static func prompt(_ c: VerseSceneContext, userSituation: String?,
                       style: ExplanationPromptStyle) -> String {
        style == .lesson ? lessonPrompt(c, userSituation: userSituation)
                         : prompt(c, userSituation: userSituation)
    }
}

// MARK: - Stub fallback (device below the RAM tier / weights not bundled)

/// Used when no on-device model is available. Returns the lesson (or verse), so the feature
/// degrades gracefully instead of disappearing.
struct StubVerseExplainer: VerseExplainer {
    var availability: ExplainerAvailability {
        .fallback("This device can't run the on-device model — here's the heart of this verse.")
    }

    func explain(_ context: VerseSceneContext, userSituation: String?) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let base = context.lesson ?? context.verseText
            continuation.yield(base)
            // The corpus `why` is a real explanation of how the verses reach this lesson, so
            // the offline floor can say more than the one-liner. Snapshots replace rather than
            // append, so yield the whole text, not just the addition.
            if let why = context.lessonWhy, !why.isEmpty {
                continuation.yield(base + "\n\n" + why)
            }
            continuation.finish()
        }
    }
}
