import Testing
import Foundation
@testable import Bhagavad_Gita_Verses

struct GlossaryTests {
    private let glossary = Glossary.shared

    private func ids(_ texts: String...) -> [[String]] { glossary.marks(in: texts).map { $0.map(\.term.id) } }

    @Test func everyEntryHasADefinitionAndAUniqueID() {
        #expect(glossary.terms.count >= 50)
        #expect(Set(glossary.terms.map(\.id)).count == glossary.terms.count)
        #expect(glossary.terms.allSatisfy { !$0.definition.isEmpty && !($0.sanskrit + $0.english).isEmpty })
    }

    @Test func marksOnlyTheFirstOccurrenceAcrossALesson() {
        #expect(ids("The wise follow dharma, and dharma follows them.", "Dharma again.") == [["dharma"], []])
    }

    @Test func capsMarksPerLessonAndPrefersSanskrit() {
        let marked = ids("The Self is beyond Nature.", "Then samadhi and dharma.").flatMap { $0 }
        #expect(marked.count == Glossary.maxPerLesson)
        #expect(marked.contains("samadhi") && marked.contains("dharma"))
    }

    @Test func technicalSensesNeedTheirCapital() {
        #expect(ids("He hurt himself, his own self, in nature.") == [[]])
        #expect(ids("The Self is beyond Nature.") == [["atman", "prakriti"]])
        #expect(ids("A Brahmana spoke of Brahma.") == [[]])
    }

    @Test func skipsSanskritThatTheTextAlreadyExplains() {
        #expect(ids("Fixed on Samadhi (superconscious state).") == [[]])
    }

    @Test func pairsOfOppositesIsMarkedUnlessTheVerseExplainsIt() throws {
        let path = Bundle.main.path(forResource: "verses-formatted", ofType: "json")
        let verses = try #require(FileReader.getVerses(filePath: path))
        func marked(_ c: Int, _ v: Int) -> [String] {
            glossary.marks(in: [verses[VersesInfo.getIndexOfVerse(chapter: c, verse: v)].text])[0].map(\.term.id)
        }
        for (c, v) in [(4, 22), (5, 3), (7, 27), (7, 28)] { #expect(marked(c, v).contains("opposites")) }
        #expect(marked(2, 45) == ["vedas", "sattva"])   // the cap leaves no room
        #expect(!marked(15, 5).contains("opposites"))
    }

    @Test func ideasComeBeforeNames() {
        #expect(ids("O Kesava, tell me of dharma and the Self.") == [["dharma", "atman"]])
        #expect(ids("O Kesava, tell me of dharma.") == [["krishna", "dharma"]])
    }

    @Test func namesAreTiedToTheRightPerson() {
        #expect(ids("King Yudhishthira, the son of Kunti, blew his conch.") == [[]])
        #expect(ids("Fight, O son of Kunti.") == [["arjuna"]])
        #expect(ids("Action comes from Brahma.") == [[]])
        #expect(ids("Those who know the day of Brahma.") == [["brahma"]])
    }

    /// Every marked word in the book opens a card with that word as its title.
    @Test func cardsAreTitledWithTheWordThatWasTapped() throws {
        let path = Bundle.main.path(forResource: "verses-formatted", ofType: "json")
        for v in try #require(FileReader.getVerses(filePath: path)) {
            for m in glossary.marks(in: [v.text])[0] {
                let word = String(v.text[m.range]), title = m.term.shown(for: word).title
                #expect(word.lowercased().hasSuffix(title.lowercased()))
            }
        }
        let krishna = try #require(glossary.term(id: "krishna"))
        #expect(krishna.shown(for: "Kesava").title == "Kesava")
        #expect(krishna.shown(for: "slayer of Kesi").title == "Slayer of Kesi")
        #expect(glossary.term(id: "arjuna")?.shown(for: "O son of Kunti").title == "Son of Kunti")
    }

    @Test func everydayEnglishIsNotMarked() {
        #expect(ids("Desire, faith, knowledge and devotion; the senses, the intellect, meditation, a yogi.") == [[]])
    }

    @Test func longestFormWinsAndRelatedTermsAreNotStacked() {
        #expect(ids("Karma yoga is a yoga of karma.") == [["karma-yoga"]])
        #expect(ids("The gunas are sattva and rajas.") == [["gunas"]])
    }

    @Test func noVerseOfTheBookExceedsTheCap() throws {
        let path = Bundle.main.path(forResource: "verses-formatted", ofType: "json")
        let verses = try #require(FileReader.getVerses(filePath: path))
        for v in verses { #expect(glossary.marks(in: [v.text])[0].count <= Glossary.maxPerLesson) }
    }
}

struct LessonSessionTests {
    private func index(_ c: Int, _ v: Int) -> Int { VersesInfo.getIndexOfVerse(chapter: c, verse: v) }
    private let units = [UnitRange(chapter: 6, start: 12, end: 12), UnitRange(chapter: 6, start: 10, end: 14)]

    @Test func runsFromTheLandingVerseToTheEndOfTheLesson() throws {
        let s = try #require(LessonSession(lessonIndex: 0, landingOn: index(6, 12), units: units))
        #expect(s.verses == index(6, 12)...index(6, 14))
    }

    @Test func everyVerseIsAStepAndSoIsTheExplanation() {
        let s = LessonSession(lessonIndex: 0, verses: 10...13)
        #expect(s.progress(at: 10, arrived: 0) == 0)
        #expect(s.progress(at: 10) == 0.2 && s.progress(at: 9.5) == 0.2)
        #expect(abs(s.progress(at: 10.5) - 0.3) < 1e-9)
        #expect(s.progress(at: 13) == 0.8)
        #expect(s.explanationPosition == 14 && s.progress(at: 14) == 1 && s.progress(at: 14.6) == 1)
        let single = LessonSession(lessonIndex: 0, verses: 5...5)
        #expect(single.progress(at: 5) == 0.5 && single.progress(at: 5.5) == 0.75 && single.progress(at: 6) == 1)
    }

    @Test func wheelFadesOnTheWayOutOfTheLesson() {
        let s = LessonSession(lessonIndex: 0, verses: 10...13)
        #expect(s.presence(at: 10) == 1 && s.presence(at: 12.5) == 1 && s.presence(at: 14) == 1)
        #expect(s.presence(at: 14.25) == 0.5 && s.presence(at: 15) == 0 && s.presence(at: 9) == 0)
    }

    @Test func spinIsOneQuickCircleThenSlow() {
        #expect(LessonWheel.spin(after: 0, quickTurn: true) == 0)
        #expect(abs(LessonWheel.spin(after: 1.8, quickTurn: true) - 365.4) < 1e-9)
        #expect(abs(LessonWheel.spin(after: 11.8, quickTurn: true) - 395.4) < 1e-9)
        #expect(LessonWheel.spin(after: 10, quickTurn: false) == 30)
    }

    @Test func wheelIsSmallUpToTheIPhone16AndMediumAbove() {
        #expect([667, 812, 844, 852].allSatisfy { LessonWheel.diameter(screenHeight: $0) == 96 })
        #expect([874, 896, 932].allSatisfy { LessonWheel.diameter(screenHeight: $0) == 130 })
    }

    @Test func needsAVerseInsideTheLesson() {
        #expect(LessonSession(lessonIndex: 0, landingOn: index(2, 47), units: units) == nil)
    }
}

struct LessonExplanationTests {
    private let source = LessonExplanations(
        openers: ["grief": "Opener."],
        lessons: ["Act.": .init(explanation: "Why it follows.", connections: ["worry": "For worry."])])

    @Test func weeklyLessonShowsOnlyTheStaticExplanation() throws {
        let e = try #require(LessonExplanation(lesson: "Act.", why: "old", reference: "2.47", need: nil, source: source))
        #expect(e.connection == nil && e.body == "Why it follows.")
    }

    @Test func guidanceLeadsWithTheConnectionForTheNeed() {
        #expect(LessonExplanation(lesson: "Act.", why: nil, reference: "", need: .worry, source: source)?.connection == "For worry.")
        #expect(LessonExplanation(lesson: "Act.", why: nil, reference: "", need: .grief, source: source)?.connection == "Opener.")
    }

    @Test func rewordedLessonFallsBackToItsWhy() {
        #expect(LessonExplanation(lesson: "Reworded.", why: "Its why.", reference: "", need: nil, source: source)?.body == "Its why.")
        #expect(LessonExplanation(lesson: "Reworded.", why: nil, reference: "", need: nil, source: source) == nil)
        #expect(LessonExplanation(lesson: nil, why: "x", reference: "", need: nil, source: source) == nil)
    }

    /// Every need has an opener and every shipped lesson has something to show at the end.
    @Test func shippedAssetCoversEveryLessonAndNeed() throws {
        let shipped = LessonExplanations.shared
        let needs = Set(GuidanceNeed.allCases.map(\.rawValue))
        #expect(Set(shipped.openers.keys) == needs)
        #expect(!shipped.lessons.isEmpty)
        for (lesson, entry) in shipped.lessons {
            #expect(!entry.explanation.isEmpty, "\(lesson)")
            #expect(!entry.connections.isEmpty && needs.isSuperset(of: entry.connections.keys), "\(lesson)")
        }
        let texts = try #require(LessonTextsIndex())
        for i in 0..<texts.count {
            #expect(shipped.explanation(lesson: texts.text(forIndex: i)!, why: VerseLessonMap.why(at: i)) != nil)
        }
    }
}

struct GuidanceNeedSorterTests {
    @Test func everyWheelSelectionHasANeed() throws {
        for root in try EmotionWheelLoader.load() {
            for mid in root.children ?? [] {
                for leaf in mid.children ?? [] {
                    #expect(GuidanceNeedSorter.need(root: root.label, mid: mid.label, leaf: leaf.label) != nil,
                            "\(root.label) \(mid.label) \(leaf.label)")
                }
            }
        }
        #expect(GuidanceNeedSorter.need(root: "Sad", mid: "Lonely", leaf: "Abandoned") == .alone)
        #expect(GuidanceNeedSorter.need(root: "Mad", mid: "Hurt", leaf: "Jealous") == .anger)
        #expect(GuidanceNeedSorter.need(root: "Joyful", mid: "Playful", leaf: "Amused") == .good)
        #expect(GuidanceNeedSorter.need(root: "Sad", mid: "Guilty", leaf: "Remorse") == .guilt)
        #expect(GuidanceNeedSorter.need(root: "Sad", mid: "Guilty", leaf: "Ashamed") == .worth)
        #expect(GuidanceNeedSorter.need(root: "Sad", mid: "Depressed", leaf: "Empty") == .low)
    }

    @Test func everyPickableColorEmotionHasANeed() {
        for key in ["anger", "anxious", "fear", "jealousy", "envy", "sad", "tired", "boredom", "shame", "disgust", "calm",
                    "relaxed", "content", "gratitude", "hope", "joy", "amusement", "love", "awe", "pride", "nostalgia", "excitement"] {
            #expect(GuidanceNeedSorter.need(emotion: key) != nil, "\(key)")
        }
    }

    @Test func keywordsCoverTypedTextWithoutAppleIntelligence() {
        #expect(GuidanceNeedSorter.needFromKeywords("My dad died last month") == .grief)
        #expect(GuidanceNeedSorter.needFromKeywords("I can’t focus on anything") == .restless)
        #expect(GuidanceNeedSorter.needFromKeywords("Should I move?") == .lost)
        #expect(GuidanceNeedSorter.needFromKeywords("I lied to my friend") == .guilt)
        #expect(GuidanceNeedSorter.needFromKeywords("We keep having the same argument") == .conflict)
        #expect(GuidanceNeedSorter.needFromKeywords("Tell me something") == nil)
    }

    @Test func readsTheFirstCategoryInAReply() {
        #expect(GuidanceNeedSorter.parse(" Tired.") == .tired)
        #expect(GuidanceNeedSorter.parse("lost (or worry)") == .lost)
        #expect(GuidanceNeedSorter.parse("I can't help with that") == nil)
        #expect(GuidanceNeedSorter.parse("Slowly") == nil)
    }
}
