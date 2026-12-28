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
    private func session(_ c: Int, _ start: Int, _ end: Int) -> LessonSession {
        LessonSession(lessonIndex: 0, passage: UnitRange(chapter: c, start: start, end: end))
    }

    @Test func readsThePassageFromStartToEnd() {
        #expect(session(6, 10, 15).verses == index(6, 10)...index(6, 15))
        #expect(session(2, 47, 47).verses == index(2, 47)...index(2, 47))
    }

    @Test func everyVerseIsAStepAndSoIsTheExplanation() {
        let s = session(1, 11, 14)
        #expect(s.progress(at: 10, arrived: 0) == 0)
        #expect(s.progress(at: 10) == 0.2 && s.progress(at: 9.5) == 0.2)
        #expect(abs(s.progress(at: 10.5) - 0.3) < 1e-9)
        #expect(s.progress(at: 13) == 0.8)
        #expect(s.explanationPosition == 14 && s.progress(at: 14) == 1 && s.progress(at: 14.6) == 1)
        let single = session(1, 6, 6)
        #expect(single.progress(at: 5) == 0.5 && single.progress(at: 5.5) == 0.75 && single.progress(at: 6) == 1)
    }

    @Test func wheelFadesOnTheWayOutOfTheLesson() {
        let s = session(1, 11, 14)
        #expect(s.presence(at: 10) == 1 && s.presence(at: 12.5) == 1 && s.presence(at: 14) == 1)
        #expect(s.presence(at: 14.25) == 0.5 && s.presence(at: 15) == 0 && s.presence(at: 9) == 0)
    }

    /// At launch the pages can still be moving when the pager says it has arrived.
    @MainActor @Test func wheelWaitsForThePagesToStop() async throws {
        let wheel = LessonWheel()
        wheel.reset()
        #expect(wheel.isLanding)
        wheel.position = 5
        wheel.land()
        for step in 1...10 {
            wheel.position = 5 - Double(step) / 2.5
            try await Task.sleep(for: .milliseconds(40))
            #expect(wheel.isLanding && wheel.landings == 0 && !wheel.isVisible)
        }
        for _ in 0..<100 where wheel.isLanding { try await Task.sleep(for: .milliseconds(50)) }
        #expect(!wheel.isLanding && wheel.landings == 1)
        wheel.land()
        wheel.stopLanding()
        try await Task.sleep(for: .milliseconds(500))
        #expect(wheel.landings == 1)
    }

    @MainActor @Test func theFirstStepFillsAgainAfterLeavingTheStart() throws {
        let wheel = LessonWheel()
        wheel.arrive()
        let first = try #require(wheel.arrivedAt)
        wheel.arrive()
        #expect(wheel.arrivedAt == first)
        wheel.leaveStart()
        #expect(wheel.arrived(at: Date(), reduceMotion: false) == 0)
        wheel.arrive()
        let again = try #require(wheel.arrivedAt)
        #expect(wheel.arrived(at: again, reduceMotion: false) == 0 && wheel.arrived(at: again + 1, reduceMotion: false) == 1)
    }

    @Test func wheelIsSmallUpToTheIPhone16AndMediumAbove() {
        #expect([667, 812, 844, 852].allSatisfy { LessonWheel.diameter(screenHeight: $0) == 96 })
        #expect([874, 896, 932].allSatisfy { LessonWheel.diameter(screenHeight: $0) == 130 })
    }
}

struct WheelPhaseTests {
    private let done = LessonWheel.spinTime + LessonWheel.openTime
    private func phase(_ offset: Double, _ seconds: Double = 0, opened: Bool = false, reduceMotion: Bool = false) -> WheelPhase {
        WheelPhase(offset: offset, seconds: seconds, hasOpened: opened, reduceMotion: reduceMotion)
    }

    @Test func firstTimeTheWheelFillsThenWaitsInTheMiddleThenOpens() {
        #expect(phase(-1).fill == 0 && phase(-1).center == 0)
        let arrived = phase(0)
        #expect(arrived.fill == 1 && arrived.center == 1 && arrived.open == 0 && arrived.pageOpacity == 0)
        #expect(phase(0, LessonWheel.spinTime).open == 0 && phase(0, LessonWheel.spinTime).spin > 300)
        #expect(phase(0, done).open == 1 && phase(0, done).pageOpacity == 1 && phase(0, done).pageScale == 1)
    }

    @Test func nothingJumpsWhenTheFirstOpeningEnds() {
        let before = phase(0, done), after = phase(0, done, opened: true)
        #expect(before.open == after.open && before.pageOpacity == after.pageOpacity && before.pageScale == after.pageScale)
    }

    @Test func afterwardsItFollowsTheFinger() {
        let half = phase(-0.4, done, opened: true)
        #expect(half.open > 0 && half.open < 1 && half.spin == 0)
        #expect(phase(-1, done, opened: true).open == 0)
    }

    @Test func theWheelGlidesAfterAQuickSwipeWithoutOvershooting() {
        var value = 0.0, speed = 0.0, half = 0.0, seconds = 0.0
        while value < 0.99, seconds < 3 {
            let last = value
            (value, speed) = LessonWheel.glide(from: value, speed: speed, to: 1, seconds: 1 / 120)
            seconds += 1 / 120
            #expect(value >= last && value <= 1)
            if value < 0.5 { half = seconds }
        }
        #expect((0.1...0.3).contains(half) && (0.5...1).contains(seconds))
    }

    @MainActor @Test func theWheelOnlyGlidesOnceItHasOpened() {
        let wheel = LessonWheel()
        wheel.position = 0.4
        #expect(wheel.followed == 0.4)
        wheel.finishOpening()
        wheel.position = 1
        #expect(wheel.followed == 0.4)
        for _ in 0..<240 { wheel.glide(for: 1 / 120) }
        #expect(wheel.followed == 1)
        wheel.position = 0
        wheel.reset()
        wheel.position = 0.2
        #expect(wheel.followed == 0.2)
    }

    @Test func goingOnFadesThePageWithoutTheWheel() {
        let past = phase(0.3, done, opened: true)
        #expect(past.wheelOpacity == 0 && past.pageOpacity > 0 && past.pageOpacity < 1 && past.pageScale == 1)
        #expect(phase(1, done, opened: true).pageOpacity == 0)
    }

    /// Someone who flicked past the explanation before it opened, on the way back to it.
    @Test func comingBackToAnUnopenedPageStillPlaysTheOpening() {
        #expect(phase(1).wheelOpacity == 0 && phase(1).pageOpacity == 0)
        #expect(phase(0.2).wheelOpacity > 0 && phase(0.2).center > 0.9 && phase(0.2).pageOpacity == 0)
        #expect(phase(0, 0.5).pageOpacity == 0 && phase(0, done).pageOpacity == 1)
    }

    @Test func reduceMotionOnlyFades() {
        for offset in [-1, -0.6, -0.2, 0, 0.4] {
            let p = phase(offset, 0.5, reduceMotion: true)
            #expect(p.open == 0 && p.center == 0 && p.spin == 0 && p.pageScale == 1)
        }
        #expect(phase(0, reduceMotion: true).pageOpacity == 1 && phase(0, reduceMotion: true).wheelOpacity == 0)
    }

    @MainActor @Test func interruptedOpeningsStartOverAndTapsHurry() {
        let wheel = LessonWheel()
        wheel.startOpening()
        #expect(wheel.isOpening && wheel.hurryOpening())
        #expect(wheel.openingSeconds(at: Date()) >= LessonWheel.spinTime)
        wheel.pauseOpening()
        #expect(!wheel.isOpening && !wheel.hasOpened)
        wheel.closeUnlessOpened()
        #expect(wheel.openingSeconds(at: Date()) == 0)
        wheel.finishOpening()
        wheel.closeUnlessOpened()
        #expect(wheel.hasOpened && !wheel.hurryOpening())
        wheel.reset()
        #expect(!wheel.hasOpened)
    }
}

struct LessonExplanationTests {
    private let main = UnitRange(chapter: 2, start: 47, end: 47), other = UnitRange(chapter: 4, start: 19, end: 21)
    private let source = LessonExplanations(
        lessons: ["Act.": .init(main: .init(explanation: "Why it follows.", connections: ["worry": "For worry."], hidden: ["grief": "Only searched."]),
                                also: ["4:19-21": .init(explanation: "The other passage.", connections: [:], hidden: [:])])])

    @Test func weeklyLessonShowsOnlyTheStaticExplanation() throws {
        let e = try #require(LessonExplanation(lesson: "Act.", passage: main, need: nil, source: source))
        #expect(e.connection == nil && e.body == "Why it follows." && e.reference == "2.47")
    }

    @Test func guidanceAddsTheNoteForTheNeedAndNeverAHiddenOne() {
        #expect(LessonExplanation(lesson: "Act.", passage: main, need: .worry, source: source)?.connection == "For worry.")
        #expect(LessonExplanation(lesson: "Act.", passage: main, need: .grief, source: source)?.connection == nil)
        #expect(LessonExplanation(lesson: "Act.", passage: main, need: .good, source: source)?.connection == nil)
    }

    @Test func everyPassageHasItsOwnExplanation() throws {
        let e = try #require(LessonExplanation(lesson: "Act.", passage: other, need: nil, source: source))
        #expect(e.body == "The other passage." && e.reference == "4.19–21")
        #expect(LessonExplanation(lesson: "Reworded.", passage: main, need: nil, source: source) == nil)
    }

    /// Every passage in the app has its own text, and at least one note to be found by.
    @Test func shippedAssetCoversEveryPassageAndNeed() throws {
        let shipped = LessonExplanations.shared
        let needs = Set(GuidanceNeed.allCases.map(\.rawValue))
        #expect(shipped.lessons.count == LessonCatalog.count)
        var bodies = Set<String>(), passages = 0
        for i in 0..<LessonCatalog.count {
            let lesson = try #require(LessonCatalog.lesson(at: i))
            #expect(!LessonCatalog.passages(at: i).isEmpty, "\(lesson)")
            for passage in LessonCatalog.passages(at: i) {
                let entry = try #require(shipped.entry(lesson: lesson, passage: passage))
                bodies.insert(entry.explanation)
                passages += 1
                let shown = Set(entry.connections.keys), hidden = Set(entry.hidden.keys)
                #expect(!shown.union(hidden).isEmpty && needs.isSuperset(of: shown.union(hidden)) && shown.isDisjoint(with: hidden), "\(lesson)")
                #expect(passage.end <= VersesInfo.versesPerChapter[passage.chapter - 1], "\(passage.key)")
            }
        }
        #expect(passages == 130 && bodies.count == passages)
    }
}

struct FeelingLessonsTests {
    @Test func everyFeelingHasLessonsPickedByHand() throws {
        let map = FeelingLessons.shared
        var feelings = 0
        for root in try EmotionWheelLoader.load() {
            for mid in root.children ?? [] {
                for leaf in mid.children ?? [] {
                    let ids = map.lessons(for: .feeling(root: root.label, mid: mid.label, leaf: leaf.label))
                    #expect((2...3).contains(ids.count) && ids.allSatisfy { LessonCatalog.lesson(at: $0) != nil }, "\(leaf.label)")
                    feelings += 1
                }
            }
        }
        #expect(map.wheel.count == feelings)
    }

    /// Pins the indices to the lessons they were picked as.
    @Test func violatedOpensOnStandingUpForWhatIsRight() throws {
        let first = try #require(FeelingLessons.shared.lessons(for: .feeling(root: "Mad", mid: "Hateful", leaf: "Violated")).first)
        #expect(LessonCatalog.lesson(at: first) == "Stand up for what is right, even when it is hard.")
        #expect(LessonCatalog.passages(at: first) == [UnitRange(chapter: 2, start: 31, end: 33)])
    }
}

@MainActor
struct GuidanceSearchTests {
    @Test func everyNeedHasEnoughNotes() {
        for need in GuidanceNeed.allCases {
            #expect(GuidanceSearch.firstPerLesson(GuidanceSearch.notes(for: need)).count >= 12, "\(need)")
        }
    }

    @Test func aPassageWithANoteForTheNeedComesFirst() throws {
        for need in GuidanceNeed.allCases {
            let noted = GuidanceSearch.notes(for: need).map(\.match)
            for lesson in Set(noted.map(\.lessonIndex)) {
                #expect(noted.contains(try #require(GuidanceSearch.match(lesson: lesson, need: need))))
            }
        }
    }

    @Test func readsNoteNumbersFromAReply() {
        #expect(GuidanceSearch.picks(in: "3, 1, 12", count: 12) == [2, 0, 11])
        #expect(GuidanceSearch.picks(in: "Notes 2, 2, 0, 13 and 5.", count: 12) == [1, 4])
        #expect(GuidanceSearch.picks(in: "I can't help with that", count: 12).isEmpty)
    }

    @Test func feelingsAreAnsweredFromTheMapWithoutRepeating() async throws {
        let search = GuidanceSearch()
        let request = GuidanceRequest.feeling(root: "Sad", mid: "Lonely", leaf: "Isolated")
        var last: Int?
        for _ in 0..<12 {
            let match = try #require(await search.find(request))
            #expect(FeelingLessons.shared.lessons(for: request).contains(match.lessonIndex))
            #expect(match.need == .alone && match.lessonIndex != last)
            last = match.lessonIndex
        }
    }

    /// End to end with the bundled models, with Apple Intelligence or without.
    @Test func typedTextGetsALessonWrittenForItsNeed() async throws {
        let match = try #require(await GuidanceSearch().find(.typed("My dad died last month and I miss him")))
        #expect(match.need == .grief)
        #expect(GuidanceSearch.notes(for: .grief).map(\.match).contains(match))
    }

    @Test func notesAreRankedByMeaning() throws {
        let helper = try #require(LessonSearchHelper())
        let notes = ["Food keeps the body strong.", "The person you lost is still loved.", "Work goes on every day."]
        #expect(helper.rank(notes, for: "I'm grieving my father").first == 1)
        #expect(helper.rerank(notes, for: "I'm grieving my father").first == 1)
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
        #expect(GuidanceNeedSorter.need(root: "Mad", mid: "Critical", leaf: "Skeptical") == .lost)
        #expect(GuidanceNeedSorter.need(root: "Mad", mid: "Critical", leaf: "Judging") == .conflict)
        #expect(GuidanceNeedSorter.need(root: "Scared", mid: "Swamped", leaf: "Helpless") == .tired)
        #expect(GuidanceNeedSorter.need(root: "Scared", mid: "Confused", leaf: "Discouraged") == .worth)
    }

    @Test func everyPickableColorEmotionHasANeed() {
        for key in FeelingPalette.shared.scores.keys {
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
