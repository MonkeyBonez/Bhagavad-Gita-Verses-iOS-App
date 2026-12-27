import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Works out what a reader came for, so the right prewritten explanation can be shown.
/// The emotion wheel and color picker already say it; typed text is sorted by Apple Intelligence
/// on device, or by keywords where that isn't available. No text is ever generated for the reader.
enum GuidanceNeedSorter {
    /// Emotion labels (wheel middle and outer rings, color picker) → need.
    private static let emotions: [(GuidanceNeed, [String])] = [
        (.worry, ["anxious", "worried", "frightened", "scared", "fear", "vulnerable", "fragile"]),
        (.grief, ["grief", "agonized", "nostalgia"]),
        (.low, ["sad", "depressed", "empty", "despair", "despaired", "powerless", "numb"]),
        (.anger, ["mad", "anger", "angry", "critical", "frustrated", "annoyed", "bitter", "aggressive",
                  "hostile", "furious", "hateful", "rage", "violated", "jealous", "hurt", "let down", "disappointed", "victimized",
                  "disgust", "jealousy", "envy"]),
        (.conflict, ["judging", "judgmental"]),
        (.guilt, ["guilty", "remorse"]),
        (.worth, ["ashamed", "shame", "inferior", "inadequate", "insecure", "embarrassed", "foolish", "self-conscious", "weak",
                  "submissive", "insignificant", "small", "bashful", "discouraged"]),
        (.tired, ["overwhelmed", "swamped", "helpless", "tired"]),
        (.lost, ["skeptical", "confused", "bewildered", "lost"]),
        (.alone, ["lonely", "isolated", "abandoned", "rejected", "distant", "withdrawn"]),
        (.restless, ["boredom"]),
        (.good, ["joyful", "powerful", "peaceful", "joy", "content", "love", "calm", "relaxed", "gratitude", "hope", "amusement", "awe",
                 "pride", "excitement"]),
    ]

    private static let words: [(GuidanceNeed, [String])] = [
        (.grief, ["died", "death", "passed away", "funeral", "grieving", "miss him", "miss her", "divorce", "breakup", "broke up"]),
        (.restless, ["addict", "relapse", "sober", "drinking", "scrolling", "smoking", "craving", "procrastinat", "distract",
                     "can't focus", "habit", "meditat"]),
        (.alone, ["alone", "lonely", "no friends", "isolated"]),
        (.tired, ["exhausted", "burnt out", "burned out", "burnout", "tired", "overwhelmed", "no motivation", "no energy"]),
        (.guilt, ["guilty", "i lied", "i yelled", "i hurt", "regret", "my fault", "apologize", "i forgot", "snapping"]),
        (.conflict, ["argument", "arguing", "fight", "fighting", "stopped talking", "haven't spoken", "won't talk"]),
        (.worth, ["ashamed", "failure", "failed", "fraud", "not good enough", "hate myself", "hate my", "hate how i", "imposter",
                  "compare myself", "stupid", "ugly", "worthless", "don't deserve"]),
        (.low, ["depressed", "empty", "numb", "flat", "feel sad", "feeling sad", "hopeless", "don't enjoy", "feeling down"]),
        (.worry, ["worry", "worried", "worrying", "anxious", "anxiety", "nervous", "scared", "afraid", "waiting for"]),
        (.anger, ["angry", "furious", "betray", "forgive", "jealous", "unfair", "rude", "credit for", "passed over"]),
        (.lost, ["should i", "decide", "choose", "decision", "purpose", "what's the point", "what is the point", "who i am", "direction"]),
        (.good, ["grateful", "thankful", "happy", "excited", "proud", "finally"]),
    ]

    /// `root`, `mid` and `leaf` come from the emotion wheel. The most specific label wins.
    static func need(root: String, mid: String, leaf: String) -> GuidanceNeed? {
        for label in [leaf, mid, root].map({ $0.lowercased() }) {
            if let hit = emotions.first(where: { $0.1.contains(label) }) { return hit.0 }
        }
        return nil
    }

    static func need(emotion: String) -> GuidanceNeed? { need(root: emotion, mid: emotion, leaf: emotion) }

    static func needFromKeywords(_ text: String) -> GuidanceNeed? {
        let text = text.lowercased().replacingOccurrences(of: "’", with: "'")
        return words.first { $0.1.contains(where: text.contains) }?.0
    }

    /// First category named in a model reply.
    static func parse(_ reply: String) -> GuidanceNeed? {
        let reply = reply.lowercased()
        return GuidanceNeed.allCases
            .compactMap { need in
                reply.range(of: "\\b\(need.rawValue)\\b", options: .regularExpression).map { ($0.lowerBound, need) }
            }
            .min { $0.0 < $1.0 }?.1
    }

    /// The need behind typed text.
    static func need(for text: String) async -> GuidanceNeed? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), let need = await appleNeed(for: text) { return need }
        #endif
        return needFromKeywords(text)
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func appleNeed(for text: String) async -> GuidanceNeed? {
        // The default guardrails refuse ordinary grief and family conflict ("My dad died last
        // month"). The permissive mode is meant for working with text the user wrote, and only
        // applies to plain String replies. The reply is one category word and is never shown.
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        guard case .available = model.availability else { return nil }
        let session = LanguageModelSession(model: model, instructions: """
            Sort what a person wrote into the one category that best fits what they need help with:
            worry: anxious, afraid, nervous about something ahead that hasn't happened yet
            grief: a death, a breakup or divorce, losing someone or something loved
            low: sad, empty, flat or numb, with no clear loss behind it
            anger: someone else wronged them: betrayed, cheated on, treated unfairly, not thanked; or resentful, jealous
            conflict: an argument, tension or silence with a partner, relative, friend or roommate
            guilt: they themselves hurt, lied to, snapped at or let down someone, and regret it
            worth: failed at something, not good enough, ashamed of who they are, insecure, comparing themselves
            tired: exhausted, overwhelmed, burnt out, caring for others without rest
            lost: a decision to make, unsure of direction, purpose or meaning
            alone: lonely, left out, isolated, missing connection
            restless: habits, addiction, relapse, cravings, distraction, putting things off, a mind that won't settle
            good: happy, grateful, proud, confident, calm
            Reply with the category word only.
            """)
        let reply = try? await session.respond(to: "The person wrote: \(text)",
                                               options: GenerationOptions(sampling: .greedy)).content
        return reply.flatMap(parse)
    }
    #endif
}
