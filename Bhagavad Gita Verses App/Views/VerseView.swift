import StoreKit
import SwiftUI
import UIKit

struct VerseView: View {
    @State var viewModel: QuoteModel
    @Binding var isExternalCoverPresented: Bool
    
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    
    @State var screenWidth = CGFloat(0)
    @State var screenHeight = CGFloat(0)
    
    @State private var pager: VersePager
    // Guidance sheet state
    @State private var showGuidanceSheet: Bool = false
    @State private var showingEmotionWheel: Bool = false
    @State private var showingColorPicker: Bool = false
    /// The color screen's "Something else" goes to the wheel, once the first cover is gone.
    @State private var wheelAfterColorPicker: Bool = false
    @State private var showingBookmarkList: Bool = false
    /// The lesson being read. Only the weekly verse and guidance start one, so only they end in an explanation.
    @State private var session: LessonSession?
    /// Whether that is the weekly lesson, the only one that ends in a nudge.
    @State private var isWeeklyLesson = false
    /// When the explanation of the weekly lesson was reached.
    @State private var finishedReading: Date?
    @State private var isOfferingWidget = false
    @State private var showingWidgetHowTo = false
    @State private var safeAreaTop = CGFloat(0)
    @State private var wheel = LessonWheel()
    @State private var definition: GlossaryTerm?
    /// The word is low on the page, so its definition goes at the top instead of over it.
    @State private var definesAtTop = false
    @State private var lastDefinitionTap = Date.distantPast
    /// When a drag last started or ended. A short drag is also reported as a tap.
    @State private var lastDrag = Date.distantPast
    @State private var scrollPhase = ScrollPhase.idle
    @State private var turner = PageTurner()
    @State private var lastTurn = Date.distantPast
    @AppStorage(DefaultsKeys.definitionHintSeen, store: SharedDefaults.defaults) private var definitionHintSeen = false
    @State private var guidanceQuery: String = ""
    @State private var guidance = GuidanceSearch()
    @State private var guidanceError: String? = nil
    
    let buttonClickPadding = 30.0
    private let fadeThreshold: CGFloat = 0.4
    
    // Cubic easeInOut mapping for 0...1 → 0...1
    private func easeInOut01(_ t: CGFloat) -> CGFloat {
        let x = max(0, min(1, t))
        return (3 * x * x) - (2 * x * x * x)
    }
    
    init(dailyQuoteModel: QuoteModel = QuoteModel(), isExternalCoverPresented: Binding<Bool> = .constant(false)) {
        self._viewModel = State(initialValue: dailyQuoteModel)
        self._isExternalCoverPresented = isExternalCoverPresented
        self._pager = State(initialValue: VersePager(verseCount: dailyQuoteModel.totalVerseCount,
                                                     index: dailyQuoteModel.currentGlobalIndex))
    }
    
    init(quote: String, author: String, chapter: Int, verse: Int, isExternalCoverPresented: Binding<Bool> = .constant(false)) {
        self.init(dailyQuoteModel: QuoteModel(quote: quote, author: author, chapter: chapter, verse: verse),
                  isExternalCoverPresented: isExternalCoverPresented)
    }
    
    /// Whether what is on screen is bookmarked: the lesson on its explanation, otherwise the verse.
    private var isSaved: Bool { pager.isOnExplanation ? isLessonSaved : viewModel.bookmarked }

    private var isLessonSaved: Bool {
        guard let session, let lesson = LessonCatalog.lesson(at: session.lessonIndex) else { return false }
        return viewModel.isSaved(lesson, passage: session.passage)
    }

    private var foregroundColor: Color {
        colorScheme == .light ? AppColors.lightPeacock : isSaved ? AppColors.lavender : AppColors.parchment
    }
    
    private func foregroundColorForQuote(bookmarked: Bool) -> Color {
        colorScheme == .light ? AppColors.lightPeacock : bookmarked ? AppColors.lavender : AppColors.parchment
    }
    
    private var footerActionView: some View {
        return HStack() {
            bookmarkButtonView
            Spacer()
            shareButtonView
        }
        .foregroundStyle(foregroundColor)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private var headerActionView: some View {
        HStack(spacing: 0) {
            viewBookmarkedView
            Spacer()
            guidanceButtonView
        }
        .foregroundStyle(foregroundColor)
    }
    
    @ViewBuilder
    private func actionIcon(systemName: String) -> some View {
        Image(systemName: systemName)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: 26)
            .padding(buttonClickPadding)
            .contentShape(Rectangle())
    }
    
    private var shareText: String {
        pager.isOnExplanation ? session.flatMap(explanation)?.shareText ?? viewModel.shareText : viewModel.shareText
    }

    private var shareButtonView: some View {
        AnimatedTap(content: {
            ShareLink(item: shareText) {
                actionIcon(systemName: "square.and.arrow.up")
            }
        }, onTap: { })
    }
    
    private var bookmarkButtonView: some View {
        AnimatedTap(content: {
            actionIcon(systemName: isSaved ? "bookmark.fill" : "bookmark")
        }, onTap: {
            let wasBookmarked = isSaved
            if pager.isOnExplanation, let session, let lesson = LessonCatalog.lesson(at: session.lessonIndex) {
                viewModel.lessonBookmarkTapped(lesson, passage: session.passage)
            } else {
                viewModel.bookmarkTapped()
            }
            if !wasBookmarked {
                // Added a bookmark; skip soft haptic if this is the very first bookmark
                if viewModel.bookmarkCount > 1 {
                    triggerSoftBookmarkHaptic()
                }
                else{
                    triggerStrongBookmarkHaptic()
                }
            }
        })
    }
    
    private var viewBookmarkedView: some View {
        AnimatedTap(content: {
            actionIcon(systemName: "book.pages")
                .foregroundStyle(viewModel.hasBookmarks ? foregroundColor : .clear)
                .symbolEffect(.bounce, value: viewModel.viewBookmarkAddIndicator)
        }, onTap: {
            if viewModel.hasBookmarks {
                showingBookmarkList = true
            }
        })
    }

    private var guidanceButtonView: some View {
        Menu {
            Section("Gita Guidance") {
                Button {
                    showingEmotionWheel = true
                } label: {
                    Label("Identify Emotion", systemImage: "smallcircle.circle")
                }
                Button {
                    guidanceQuery = ""
                    showGuidanceSheet = true
                } label: {
                    Label("Describe Feelings", systemImage: "pencil")
                }
                Button {
                    showingColorPicker = true
                } label: {
                    Label("Pick Color", systemImage: "paintpalette")
                }
            }
        } label: {
            actionIcon(systemName: "sparkles")
        }
        .fullScreenCover(isPresented: $showGuidanceSheet) {
            JournalSheetView(
                query: $guidanceQuery,
                onSearch: { runGuidanceSearch(.typed(guidanceQuery.trimmingCharacters(in: .whitespacesAndNewlines))) },
                onClose: { showGuidanceSheet = false }
            )
        }
        .fullScreenCover(isPresented: $showingEmotionWheel) {
            EmotionWheelContainerView(isBookmarked: isSaved, onSelect: { request in
                showingEmotionWheel = false
                runGuidanceSearch(request)
            })
        }
        .fullScreenCover(isPresented: $showingColorPicker, onDismiss: {
            if wheelAfterColorPicker {
                wheelAfterColorPicker = false
                showingEmotionWheel = true
            }
        }) {
            ColorPickerSheetView(onClose: { showingColorPicker = false },
                                 onSubmit: { request in
                                     showingColorPicker = false
                                     runGuidanceSearch(request)
                                 },
                                 onSomethingElse: {
                                     wheelAfterColorPicker = true
                                     showingColorPicker = false
                                 })
        }
        .sheet(isPresented: $showingBookmarkList) {
            BookmarkListView(isBookmarkedTheme: isSaved, bookmarks: bookmarks, onSelect: { bookmark in
                showingBookmarkList = false
                // Navigate to the tapped bookmark after the sheet dismisses
                DispatchQueue.main.async { open(bookmark) }
            }, onClose: { showingBookmarkList = false })
            .presentationDetents([.medium, .large])
            .presentationContentInteraction(.scrolls)
        }
    }
    
    /// In the order of the book, with a lesson just before its first verse.
    private var bookmarks: [Bookmark] {
        let lessons = viewModel.savedLessons.compactMap { saved -> Bookmark? in
            guard let index = LessonCatalog.index(of: saved.lesson),
                  let explanation = LessonExplanation(lesson: saved.lesson, passage: saved.passage, need: nil) else { return nil }
            return Bookmark(verse: saved.firstVerse, lesson: LessonSession(lessonIndex: index, passage: saved.passage),
                            title: saved.lesson, text: explanation.body)
        }
        let verses = viewModel.bookmarkedGlobalIndices.map { index in
            let verse = viewModel.verse(atGlobalIndex: index)
            return Bookmark(verse: index, title: "\(verse.chapterNumber).\(verse.verseNumber)", text: verse.text)
        }
        return (lessons + verses).enumerated().sorted { ($0.element.verse, $0.offset) < ($1.element.verse, $1.offset) }.map(\.element)
    }

    /// A saved lesson starts at its first verse and ends on its explanation.
    private func open(_ bookmark: Bookmark) {
        let current = pager.selectedIndex
        guard bookmark.lesson != nil || bookmark.verse != current || pager.isOnExplanation else { return }
        begin(bookmark.lesson)
        // Page in the direction of travel
        pager.navigate(to: bookmark.verse, approach: bookmark.verse > current ? .fromBehind : .fromAhead)
    }

    private func triggerSoftBookmarkHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.prepare()
        generator.impactOccurred(intensity: 0.5)
    }

    private func triggerStrongBookmarkHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.prepare()
        generator.impactOccurred(intensity: 0.6)
    }
    
    // Reusable micro-animation wrapper for tap interactions
    private struct AnimatedTap<Content: View>: View {
        let content: () -> Content
        let onTap: () -> Void
        @State private var scale: CGFloat = 1.0
        var body: some View {
            content()
                .scaleEffect(scale)
                .simultaneousGesture(TapGesture().onEnded {
                    scale = 0.9
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.6)) {
                        scale = 1.0
                    }
                    onTap()
                })
        }
    }
    
    private func quoteFooterView(quote: Verse) -> some View {
        VStack(spacing: -1) {
            Text(viewModel.author)
                .font(.custom(Fonts.verseFontName, size: 20))
                .bold()
            Text("\(quote.chapterNumber).\(quote.verseNumber)")
                .font(.custom(Fonts.supportingFontName, size: 18))
        }
    }
    
    @ViewBuilder
    private func page(_ id: Int) -> some View {
        if id == VersePager.explanationPage { explanationPage } else { quotePage(globalIndex: id) }
    }

    private func quotePage(globalIndex: Int) -> some View {
        GeometryReader { geo in
            // How far the page is from the middle of the screen.
            let dx = geo.frame(in: .named("scroll")).midX - screenWidth / 2
            verseContent(globalIndex: globalIndex, dx: dx)
                .opacity(sharesSwipeWithExplanation(globalIndex, dx: dx) ? max(0, 1 - 1.6 * abs(dx) / max(screenWidth, 1)) : 1)
                .modifier(UncoveredByWheel(wheel: wheel, session: globalIndex == session?.verses.upperBound ? session : nil))
        }
        .containerRelativeFrame(.horizontal)
        .id(globalIndex)
    }

    /// The explanation doesn't slide, so the verses on either side of it fade as they pass over it.
    private func sharesSwipeWithExplanation(_ index: Int, dx: CGFloat) -> Bool {
        guard !pager.isAnimating, let last = session?.verses.upperBound else { return false }
        return (index == last && dx < 0) || (index == last + 1 && dx > 0)
    }

    private func verseContent(globalIndex: Int, dx: CGFloat) -> some View {
        let verse = viewModel.verse(atGlobalIndex: globalIndex)
        let normalized = min(abs(dx) / max(screenWidth, 1) / fadeThreshold, 1)
        return VStack(spacing: 0) {
            // Centers the verse, but keeps it clear of the wheel during a lesson.
            Spacer(minLength: wheelClearance(forVerse: globalIndex))
            DefinableText(text: verse.text, marks: marks(forVerse: globalIndex), onDefine: showDefinition)
                .font(.custom(Fonts.verseFontName, size: 30))
                .minimumScaleFactor(20/30)
                .multilineTextAlignment(.center)
                .padding(.bottom, 16)
            quoteFooterView(quote: verse)
                .offset(x: -dx)
                .opacity(max(0, 1.0 - easeInOut01(normalized)))
            Spacer(minLength: 0)
        }
        .foregroundStyle(foregroundColorForQuote(bookmarked: verse.bookmarked))
        .padding(25)
        .padding(.bottom, 144) // leave toolbar area free
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var explanationPage: some View {
        if let session, let explanation = explanation(for: session) {
            GeometryReader { geo in
                let dx = geo.frame(in: .named("scroll")).minX
                ExplanationPage(explanation: explanation, colors: PageColors(colorScheme, isBookmarked: isLessonSaved),
                                wheelDiameter: wheelDiameter, numberY: screenHeight * 0.36 - safeAreaTop, onDefine: showDefinition)
                    .modifier(RevealedByWheel(wheel: wheel, session: session))
                    // It stands still while the wheel opens onto it.
                    .offset(x: -dx)
                    .opacity(abs(dx) < geo.size.width - 0.5 ? 1 : 0)
            }
            .containerRelativeFrame(.horizontal)
            .id(VersePager.explanationPage)
        }
    }

    var background: some View {
        colorScheme == .light ? (isSaved ? AppColors.lavender.linearGradient : AppColors.parchment.linearGradient) : AppColors.peacockBackground
    }
    
    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            
            // Wrap the horizontal scroll in a full-screen content shape to capture drags anywhere
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(pager.pages, id: \.self) { page($0) }
                }
                .scrollTargetLayout()
                .background(ScrollViewFinder { turner.scrollView = $0 })
            }
            .contentShape(Rectangle())
            .simultaneousGesture(
                SpatialTapGesture()
                    .onEnded { value in
                        turnPage(tappedAt: value.location)
                    }
            )
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .coordinateSpace(.named("scroll"))
            .scrollPosition(id: $pager.scrollPosition, anchor: .center)
            .onScrollGeometryChange(for: Double.self) { geo in
                geo.containerSize.width > 0 ? geo.contentOffset.x / geo.containerSize.width : 0
            } action: { _, position in
                wheel.position = position
            }
            .onScrollPhaseChange { old, phase in
                if old == .interacting || phase == .interacting { lastDrag = Date() }
                scrollPhase = phase
                guard !pager.isAnimating, !turner.isTurning, session != nil, !wheel.isLanding || phase == .interacting else { return }
                if phase == .idle { readerSettled() } else { readerMoved() }
            }
            .opacity(pager.opacity)
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear {
                            screenWidth = geometry.size.width
                            safeAreaTop = geometry.safeAreaInsets.top
                            screenHeight = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom
                        }
                }
            )
            .onChange(of: pager.scrollPosition) { _, newValue in
                guard !pager.isAnimating, let newValue else { return }
                pager.didScroll(to: newValue)
                viewModel.setCurrentByGlobalIndex(pager.selectedIndex)
                definition = nil
            }
            if let session {
                LessonWheelView(wheel: wheel, session: session, diameter: wheelDiameter, color: foregroundColor, topInset: safeAreaTop)
            }
            VStack {
                headerActionView
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 30)
            .ignoresSafeArea()
            VStack {
                Spacer()
                footerActionView
                    .padding(.horizontal, 20)
            }
            .padding(.bottom, 11)
            .ignoresSafeArea()
            definitionOverlay
            if isOfferingWidget, pager.isOnExplanation {
                WidgetOffer(lesson: session.flatMap { LessonCatalog.lesson(at: $0.lessonIndex) },
                            onShow: { showingWidgetHowTo = true },
                            onClose: { withAnimation(.smooth(duration: 0.4)) { isOfferingWidget = false } })
                    .padding(.bottom, 70) // clear of the toolbar
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: finishedReading) { await nudgeAfterReading() }
        .sheet(isPresented: $showingWidgetHowTo, onDismiss: { isOfferingWidget = false }) { WidgetHowTo() }
        .allowsHitTesting(!pager.isAnimating)
        .onChange(of: scenePhase) { oldPhase, newPhase in
            viewModel.scenePhaseChange(from: oldPhase, to: newPhase)
            // Do not dismiss presentations while guidance covers are shown
            if isExternalCoverPresented || showGuidanceSheet || showingEmotionWheel || showingColorPicker || showingBookmarkList || showingWidgetHowTo { return }
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                window.rootViewController?.dismiss(animated: false)
            }
        }
        // Respond to external verse changes (e.g., deeplink to quote of the day)
        .onChange(of: viewModel.quote) { _, _ in
            // Turning a page changes the quote too, and the pager is already there.
            if !pager.isAnimating, viewModel.currentGlobalIndex != pager.selectedIndex {
                turner.stop()
                pager.jump(to: viewModel.currentGlobalIndex)
            }
        }
        .onChange(of: wheel.landings) { _, _ in
            wheel.arrive()
            if let session, !pager.isOnExplanation, session.verses.contains(pager.selectedIndex) { wheel.show(over: 0.5) }
            readerSettled()
        }
        // Run intro animation when we arrive at verse-of-day via deeplink or cold start
        .onChange(of: viewModel.animateFromEndToken) { _, _ in
            if isExternalCoverPresented {
                return   // the intro runs when the cover is dismissed
            }
            startLesson()
            pager.navigate(to: viewModel.currentGlobalIndex)
        }
        .onChange(of: viewModel.wantsGuidance, initial: true) { _, _ in openGuidanceIfAsked() }
        .onChange(of: isExternalCoverPresented) { oldValue, newValue in
            // When an external cover (onboarding) is dismissed, run intro animation once
            if oldValue == true && newValue == false {
                startLesson()
                pager.navigate(to: viewModel.currentGlobalIndex)
                openGuidanceIfAsked()
            }
        }
        .onAppear {
            pager.onSettle = { [viewModel, wheel] in
                viewModel.setCurrentByGlobalIndex($0)
                wheel.land()
            }
            // Skip intro when an external cover (onboarding) is active
            if !isExternalCoverPresented {
                startLesson()
                DispatchQueue.main.async { pager.navigate(to: viewModel.currentGlobalIndex) }
            }
        }
        .alert("Guidance isn't available", isPresented: Binding(
            get: { guidanceError != nil },
            set: { if !$0 { guidanceError = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(guidanceError ?? "")
        }
        .onAppear { showingEmotionWheel = false }
        .onAppear { showingColorPicker = false }
    }
}

#Preview {
    let quote = "You have the right to perform your duty, but not to the fruits of your actions"
    let author = "Bhagavad Gita"
    let chapter = 2
    let verse = 47
    VerseView(quote: quote, author: author, chapter: chapter, verse: verse)
}

// MARK: - Reading a lesson
extension VerseView {
    /// From a shortcut. Anything already open stays: the person is in the middle of it.
    private func openGuidanceIfAsked() {
        guard viewModel.wantsGuidance, !isExternalCoverPresented else { return }
        viewModel.wantsGuidance = false
        guard !showGuidanceSheet, !showingColorPicker, !showingBookmarkList, !showingWidgetHowTo else { return }
        showingEmotionWheel = true
    }

    /// Begins the weekly verse's lesson, if that is what the app is opening on.
    private func startLesson() {
        definition = nil
        guard let pick = viewModel.weeklyPick else { return begin(nil) }
        // Verses can belong to more than one lesson, so the pick says which this is.
        let passage = LessonCatalog.passages(at: pick.lessonIndex).first { $0.chapter == pick.chapter && $0.start == pick.verse }
        begin(passage.map { LessonSession(lessonIndex: pick.lessonIndex, passage: $0) })
        isWeeklyLesson = session != nil
    }

    /// Puts a lesson in the pager, with its explanation after its last verse, or takes the last one out.
    private func begin(_ lesson: LessonSession?) {
        turner.stop()
        wheel.reset()
        isWeeklyLesson = false
        finishedReading = nil
        isOfferingWidget = false
        session = lesson.flatMap { explanation(for: $0) == nil ? nil : $0 }
        pager.explanationFollows = session?.verses.upperBound
    }

    /// The page started to move, by a swipe or a tap.
    private func readerMoved() {
        guard session != nil else { return }
        if wheel.isLanding {
            wheel.stopLanding()
            wheel.arrive()
        }
        wheel.pauseOpening()
        wheel.show()
    }

    /// The page came to rest. Nothing is decided mid-swipe, because the reader may still turn back.
    /// The lesson stays in the pager when they go on, so that they can come back to its explanation.
    private func readerSettled() {
        guard let session, !pager.isAnimating else { return }
        // Goes by where the pages are: the scroll view can report the new page after it stops.
        let pages = pager.pages, page = Int(wheel.position.rounded())
        if pages.indices.contains(page) { pager.didScroll(to: pages[page]) }
        if !pager.isOnExplanation, pager.selectedIndex < session.verses.lowerBound {
            wheel.leaveStart()
        } else {
            wheel.arrive()
        }
        if pager.isOnExplanation {
            wheel.show()
            if reduceMotion { wheel.finishOpening() } else { wheel.startOpening() }
            if isWeeklyLesson, finishedReading == nil {
                finishedReading = Date()
                NudgeStore.recordFinishedLesson()
            }
        } else if session.verses.contains(pager.selectedIndex) {
            wheel.closeUnlessOpened()
            wheel.showBriefly()
        } else {
            // Flicked past before it opened: the opening still plays when they come back.
            wheel.closeUnlessOpened()
            wheel.hide()
        }
    }

    /// Once someone has had time to read the explanation, and only if they are still on it.
    private func nudgeAfterReading() async {
        guard finishedReading != nil, (try? await Task.sleep(for: .seconds(Self.readingTime))) != nil,
              let nudge = Nudge.next(NudgeStore.history(), hasWidget: await NudgeStore.hasWidget(), now: Date()),
              isWeeklyLesson, pager.isOnExplanation, scenePhase == .active, definition == nil, !isExternalCoverPresented,
              !showGuidanceSheet, !showingEmotionWheel, !showingColorPicker, !showingBookmarkList else { return }
        NudgeStore.record(nudge)
        switch nudge {
        case .widget: withAnimation(.smooth(duration: 0.6)) { isOfferingWidget = true }
        case .rating: requestReview() // iOS decides whether anything appears
        }
    }

    private static let readingTime = 12.0

    private var wheelDiameter: CGFloat { LessonWheel.diameter(screenHeight: screenHeight) }

    /// Space to leave for the wheel above a lesson's verses.
    private func wheelClearance(forVerse index: Int) -> CGFloat {
        guard let session, session.verses.contains(index) else { return 0 }
        return LessonWheel.topPadding + wheelDiameter + LessonWheel.gap - 25 // the page's own padding
    }

    private func explanation(for session: LessonSession) -> LessonExplanation? {
        LessonExplanation(lesson: LessonCatalog.lesson(at: session.lessonIndex), passage: session.passage, need: session.need)
    }

    // MARK: Definitions

    /// Marks for one verse. The cap and "first occurrence only" apply to the whole lesson it is in.
    private func marks(forVerse index: Int) -> [GlossaryMark] {
        let verses = session.flatMap { $0.verses.contains(index) ? $0.verses : nil } ?? index...index
        return Glossary.shared.marks(in: verses.map { viewModel.verse(atGlobalIndex: $0).text })[index - verses.lowerBound]
    }

    /// `bottom` is how far down the screen the word ends.
    private func showDefinition(_ term: GlossaryTerm, bottom: CGFloat) {
        lastDefinitionTap = Date()
        definesAtTop = bottom > screenHeight - 290 // the card's height and the toolbar below it
        definitionHintSeen = true
        withAnimation(.easeOut(duration: 0.2)) { definition = term }
    }

    /// The page listens for taps anywhere, including on a dotted word, and the word's own tap can
    /// be delivered after the page's. So wait a moment, and don't turn if a word was tapped.
    private func turnPage(tappedAt location: CGPoint) {
        let forward = location.x >= screenWidth / 2
        let tapped = Date()
        let cardWasOpen = definition != nil
        let wasDragging = scrollPhase == .interacting || turner.isSwiping
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            let recent = tapped.addingTimeInterval(-0.1)
            guard !wasDragging, !turner.isSwiping, !pager.isAnimating, lastDrag < recent, lastDefinitionTap < recent else { return }
            if cardWasOpen {
                withAnimation(.easeOut(duration: 0.2)) { definition = nil }
            } else if forward, pager.isOnExplanation, wheel.hurryOpening() {
                return
            } else {
                turn(by: forward ? 1 : -1)
            }
        }
    }

    private func finishTurn(at page: Int) {
        pager.didTurn(to: page)
        viewModel.setCurrentByGlobalIndex(pager.selectedIndex)
        readerSettled()
    }

    private func turn(by step: Int) {
        guard Date().timeIntervalSince(lastTurn) > 0.12 else { return } // the same tap, reported twice
        lastTurn = Date()
        guard !reduceMotion, turner.turn(by: step, pageCount: pager.pages.count, onEnd: finishTurn) else { return pager.go(by: step) }
        if turner.isTurning { readerMoved() }
    }

    private var definitionOverlay: some View {
        VStack {
            if !definesAtTop || definition == nil { Spacer() }
            if let definition {
                DefinitionCard(term: definition, isBookmarked: isSaved, edge: definesAtTop ? .top : .bottom) {
                    withAnimation(.easeOut(duration: 0.2)) { self.definition = nil }
                }
                if definesAtTop { Spacer() }
            } else if !definitionHintSeen, !isExternalCoverPresented, !pager.isAnimating, !pager.isOnExplanation,
                      !marks(forVerse: pager.selectedIndex).isEmpty {
                DefinitionHint(isBookmarked: isSaved) { withAnimation { definitionHintSeen = true } }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 40) // clear of the menu
        .padding(.bottom, 86) // clear of the toolbar
    }
}

// MARK: - Guidance search
extension VerseView {
    private func runGuidanceSearch(_ request: GuidanceRequest) {
        showGuidanceSheet = false
        let origin = pager.selectedIndex
        definition = nil
        // Pages away and out of sight until the search is done, then back in onto its verse
        pager.leave(reduceMotion: reduceMotion)
        begin(nil)
        Task {
            if let match = await guidance.find(request) {
                let lesson = LessonSession(lessonIndex: match.lessonIndex, passage: match.passage, need: match.need)
                begin(lesson)
                pager.navigate(to: lesson.verses.lowerBound)
            } else {
                pager.navigate(to: origin)
                // An alert can't present while the guidance screen is still closing
                try? await Task.sleep(for: .seconds(0.8))
                guidanceError = "Something went wrong finding a verse. Please try again."
            }
        }
    }
}

// MARK: - Emotion Wheel Container
extension VerseView {
    struct EmotionWheelContainerView: View {
        @Environment(\.colorScheme) private var colorScheme
        let isBookmarked: Bool
        let onSelect: (GuidanceRequest) -> Void
        @State private var nodes: [EmotionNode] = []
        var body: some View {
            ZStack {
                (colorScheme == .light ? AppColors.parchment.linearGradient : AppColors.peacockBackground)
                    .ignoresSafeArea()
                Group {
                    if nodes.isEmpty {
                        ProgressView()
                            .task {
                                if let loaded = try? EmotionWheelLoader.load() { nodes = loaded }
                            }
                    } else {
                        EmotionWheelView(roots: nodes, onSelect: onSelect)
                    }
                }
            }
        }
    }
}
