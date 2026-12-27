import SwiftUI
import UIKit

struct VerseView: View {
    @State var viewModel: QuoteModel
    @Binding var isExternalCoverPresented: Bool
    
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    @State var screenWidth = CGFloat(0)
    @State var screenHeight = CGFloat(0)
    
    @State private var pager: VersePager
    // Guidance sheet state
    @State private var showGuidanceSheet: Bool = false
    @State private var showingEmotionWheel: Bool = false
    @State private var showingColorPicker: Bool = false
    @State private var showingBookmarkList: Bool = false
    @State private var explanation: LessonExplanation?
    /// The lesson being read, if the reader arrived at one (weekly verse, link or guidance).
    @State private var session: LessonSession?
    @State private var wheel = LessonWheel()
    /// The verse the pager last came to rest on.
    @State private var settledIndex: Int?
    @State private var definition: GlossaryTerm?
    @State private var lastDefinitionTap = Date.distantPast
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
    
    private var foregroundColor: Color {
        colorScheme == .light ? AppColors.lightPeacock : viewModel.bookmarked ? AppColors.lavender : AppColors.parchment
    }
    
    private func foregroundColorForQuote(bookmarked: Bool) -> Color {
        colorScheme == .light ? AppColors.lightPeacock : bookmarked ? AppColors.lavender : AppColors.parchment
    }
    
    private var footerActionView: some View {
        return HStack() {
            bookmarkButtonView
            Spacer()
            explainButtonView
            Spacer()
            shareButtonView
        }
        .foregroundStyle(foregroundColor)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .sheet(item: $explanation) { VerseExplanationSheet(explanation: $0) }
    }

    /// Hidden on verses that belong to no lesson: explanations are written per lesson.
    private var explainButtonView: some View {
        let current = currentExplanation
        return AnimatedTap(content: {
            actionIcon(systemName: "quote.bubble")
                .foregroundStyle(current == nil ? .clear : foregroundColor)
        }, onTap: {
            definition = nil
            explanation = current
        })
        .accessibilityHidden(current == nil)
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
    
    private var shareButtonView: some View {
        AnimatedTap(content: {
            ShareLink(item: viewModel.shareText) {
                actionIcon(systemName: "square.and.arrow.up")
            }
        }, onTap: { })
    }
    
    private var bookmarkButtonView: some View {
        AnimatedTap(content: {
            actionIcon(systemName: viewModel.bookmarked ? "bookmark.fill" : "bookmark")
        }, onTap: {
            let wasBookmarked = viewModel.bookmarked
            viewModel.bookmarkTapped()
            if !wasBookmarked {
                // Added a bookmark; skip soft haptic if this is the very first bookmark
                let bookmarkCount = viewModel.bookmarkedGlobalIndices.count
                if bookmarkCount > 1 {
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
            #if DEBUG
            Section("Debug") {
                Button("Show definition tip again") { definitionHintSeen = false }
            }
            #endif
        } label: {
            actionIcon(systemName: "sparkles")
        }
        .fullScreenCover(isPresented: $showGuidanceSheet) {
            JournalSheetView(
                query: $guidanceQuery,
                isSearching: guidance.isSearching,
                onSearch: { runGuidanceSearch(text: guidanceQuery) },
                onClose: { showGuidanceSheet = false }
            )
        }
        .fullScreenCover(isPresented: $showingEmotionWheel) {
            EmotionWheelContainerView(isBookmarked: viewModel.bookmarked, onQuery: { query, need in
                showingEmotionWheel = false
                runGuidanceSearch(text: query, need: need)
            })
        }
        .fullScreenCover(isPresented: $showingColorPicker) {
            ColorPickerSheetView(initialColor: colorScheme == .light ? AppColors.lightPeacock : AppColors.lavender,
                                 onPick: { _ in showingColorPicker = false },
                                 onClose: { showingColorPicker = false },
                                 onSubmitQuery: { query, need in
                                     showingColorPicker = false
                                     runGuidanceSearch(text: query, need: need)
                                 })
        }
        .sheet(isPresented: $showingBookmarkList) {
            BookmarkListView(
                isBookmarkedTheme: viewModel.bookmarked,
                indices: viewModel.bookmarkedGlobalIndices,
                verseProvider: { idx in viewModel.verse(atGlobalIndex: idx) },
                onSelect: { idx in
                    showingBookmarkList = false
                    // Navigate to the tapped bookmark after the sheet dismisses
                    DispatchQueue.main.async {
                        let current = viewModel.currentGlobalIndex
                        if idx != current {
                            session = nil
                            // Page in the direction of travel
                            pager.navigate(to: idx, approach: idx > current ? .fromBehind : .fromAhead)
                        }
                    }
                },
                onClose: { showingBookmarkList = false }
            )
            .presentationDetents([.medium, .large])
            .presentationContentInteraction(.scrolls)
        }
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
    
    private func quotePage(globalIndex: Int) -> some View {
        let verse = viewModel.verse(atGlobalIndex: globalIndex)
        return GeometryReader { geo in
            let frame = geo.frame(in: .named("scroll"))
            let centerX = screenWidth / 2
            let dx = frame.midX - centerX
            let distanceFromCenter = abs(dx) / max(screenWidth, 1)
            let normalized = min(distanceFromCenter / fadeThreshold, 1)
            let opacity = max(0, 1.0 - easeInOut01(normalized))
            VStack(spacing: 0) {
                // Centers the verse, but keeps it clear of the wheel during a lesson.
                Spacer(minLength: wheelClearance(forVerse: globalIndex))
                DefinableText(text: verse.text, marks: marks(forVerse: globalIndex), onDefine: showDefinition)
                    .font(.custom(Fonts.verseFontName, size: 30))
                    .minimumScaleFactor(20/30)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 16)
                quoteFooterView(quote: verse)
                    .offset(x: -dx)
                    .opacity(opacity)
                Spacer(minLength: 0)
            }
            .foregroundStyle(foregroundColorForQuote(bookmarked: verse.bookmarked))
            .padding(25)
            .padding(.bottom, 144) // leave toolbar area free
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .containerRelativeFrame(.horizontal)
        .id(globalIndex)
    }
    
    var background: some View {
        colorScheme == .light ? (viewModel.bookmarked ? AppColors.lavender.linearGradient : AppColors.parchment.linearGradient) : AppColors.peacockBackground
    }
    
    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            
            // Wrap the horizontal scroll in a full-screen content shape to capture drags anywhere
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<pager.verseCount, id: \.self) { index in
                        quotePage(globalIndex: index)
                    }
                }
                .scrollTargetLayout()
            }
            .contentShape(Rectangle())
            .simultaneousGesture(
                SpatialTapGesture()
                    .onEnded { value in
                        turnPage(forward: value.location.x >= screenWidth / 2)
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
            .onScrollPhaseChange { _, phase in
                guard !pager.isAnimating else { return }
                if phase == .idle {
                    readerSettled(on: pager.selectedIndex)
                } else if session != nil {
                    wheel.show()
                }
            }
            .opacity(pager.opacity)
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear {
                            screenWidth = geometry.size.width
                            screenHeight = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom
                        }
                }
            )
            .onChange(of: pager.scrollPosition) { _, newValue in
                guard !pager.isAnimating, let newValue else { return }
                pager.didScroll(to: newValue)
                viewModel.setCurrentByGlobalIndex(newValue)
                definition = nil
            }
            if let session {
                LessonWheelView(wheel: wheel, session: session, diameter: wheelDiameter, color: foregroundColor)
                    .padding(.top, LessonWheel.topPadding)
                    .frame(maxHeight: .infinity, alignment: .top)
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
        }
        .allowsHitTesting(!pager.isAnimating)
        .onChange(of: scenePhase) { oldPhase, newPhase in
            viewModel.scenePhaseChange(from: oldPhase, to: newPhase)
            // Do not dismiss presentations while guidance covers are shown
            if isExternalCoverPresented || showGuidanceSheet || showingEmotionWheel || showingColorPicker || showingBookmarkList || explanation != nil { return }
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                window.rootViewController?.dismiss(animated: false)
            }
        }
        // Respond to external verse changes (e.g., deeplink to quote of the day)
        .onChange(of: viewModel.quote) { _, _ in
            if !pager.isAnimating { pager.jump(to: viewModel.currentGlobalIndex) }
        }
        // Run intro animation when we arrive at verse-of-day via deeplink or cold start
        .onChange(of: viewModel.animateFromEndToken) { _, _ in
            if isExternalCoverPresented {
                return   // the intro runs when the cover is dismissed
            }
            // The verse is changing underneath, so an open explanation would be for the wrong one.
            explanation = nil
            startLesson()
            pager.navigate(to: viewModel.currentGlobalIndex)
        }
        .onChange(of: isExternalCoverPresented) { oldValue, newValue in
            // When an external cover (onboarding) is dismissed, run intro animation once
            if oldValue == true && newValue == false {
                startLesson()
                pager.navigate(to: viewModel.currentGlobalIndex)
            }
        }
        .onAppear {
            pager.onSettle = { [viewModel, wheel] in
                viewModel.setCurrentByGlobalIndex($0)
                settledIndex = $0
                wheel.showBriefly()
            }
            // Skip intro when an external cover (onboarding) is active
            if !isExternalCoverPresented {
                startLesson()
                DispatchQueue.main.async { pager.navigate(to: viewModel.currentGlobalIndex) }
            }
        }
        // The full circle stays above the explanation it opened, and fades once that is closed.
        .onChange(of: explanation == nil) { _, closed in
            if closed { wheel.showBriefly() }
        }
        .alert("Guidance isn't available", isPresented: Binding(
            get: { guidanceError != nil },
            set: { if !$0 { guidanceError = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(guidanceError ?? "")
        }
        #if DEBUG
        .overlay(alignment: .bottom) {
            if let benchmark = guidance.appleBenchmark {
                Text(benchmark)
                    .font(.caption2.monospacedDigit())
                    .multilineTextAlignment(.center)
                    .padding(8)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
                    .padding(.bottom, 105)
                    .allowsHitTesting(false)
            }
        }
        #endif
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
    /// Begins the lesson of the verse the app is opening on, if it has one.
    private func startLesson() {
        definition = nil
        guard !viewModel.isResuming else { return session = nil }
        let verse = viewModel.quote
        session = VerseLessonMap.index(chapter: verse.chapterNumber, verse: verse.verseNumber).flatMap {
            LessonSession(lessonIndex: $0, landingOn: viewModel.currentGlobalIndex, units: VerseLessonMap.units(at: $0))
        }
    }

    /// The page came to rest. Nothing is decided mid-swipe, because the reader may still turn back.
    private func readerSettled(on index: Int) {
        guard session != nil else { return }
        guard index != settledIndex else { return wheel.showBriefly() }
        settledIndex = index
        switch session?.move(to: index) {
        case .finished:
            if let session { viewModel.lessonFinished(lessonIndex: session.lessonIndex, verses: session.verses) }
            let finished = session.flatMap(explanation(for:))
            wheel.show()
            // A moment to see the circle complete.
            Task {
                try? await Task.sleep(for: .seconds(0.25))
                if settledIndex == index, let finished { explanation = finished } else { wheel.showBriefly() }
            }
        case .left:
            wheel.hide()
            session = nil
        case .reading, .none:
            wheel.showBriefly()
        }
    }

    private var wheelDiameter: CGFloat { LessonWheel.diameter(screenHeight: screenHeight) }

    /// Space to leave above a lesson's verses, and the one after, which the finished wheel sits over.
    private func wheelClearance(forVerse index: Int) -> CGFloat {
        guard let session, session.verses.contains(index) || index == session.verses.upperBound + 1 else { return 0 }
        return LessonWheel.topPadding + wheelDiameter + LessonWheel.gap - 25 // the page's own padding
    }

    private func explanation(for session: LessonSession) -> LessonExplanation? {
        LessonExplanation(lesson: VerseLessonMap.lesson(at: session.lessonIndex),
                          why: VerseLessonMap.why(at: session.lessonIndex),
                          reference: reference(VerseLessonMap.units(at: session.lessonIndex)),
                          need: session.need)
    }

    /// What the explain button opens: the lesson being read, or else the current verse's lesson.
    private var currentExplanation: LessonExplanation? {
        if let session, session.verses.contains(pager.selectedIndex) { return explanation(for: session) }
        let verse = viewModel.quote
        return VerseLessonMap.index(chapter: verse.chapterNumber, verse: verse.verseNumber).flatMap {
            explanation(for: LessonSession(lessonIndex: $0, verses: 0...0))
        }
    }

    private func reference(_ units: [UnitRange]) -> String {
        guard let u = units.max(by: { $0.end - $0.start < $1.end - $1.start }) else { return "" }
        return u.start == u.end ? "\(u.chapter).\(u.start)" : "\(u.chapter).\(u.start)–\(u.end)"
    }

    // MARK: Definitions

    /// Marks for one verse. The cap and "first occurrence only" apply to the whole lesson it is in.
    private func marks(forVerse index: Int) -> [GlossaryMark] {
        let verses = session.flatMap { $0.verses.contains(index) ? $0.verses : nil } ?? index...index
        return Glossary.shared.marks(in: verses.map { viewModel.verse(atGlobalIndex: $0).text })[index - verses.lowerBound]
    }

    private func showDefinition(_ term: GlossaryTerm) {
        lastDefinitionTap = Date()
        definitionHintSeen = true
        withAnimation(.easeOut(duration: 0.2)) { definition = term }
    }

    /// The page listens for taps anywhere, including on a dotted word, and the word's own tap can
    /// be delivered after the page's. So wait a moment, and don't turn if a word was tapped.
    private func turnPage(forward: Bool) {
        let tapped = Date()
        let cardWasOpen = definition != nil
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            guard lastDefinitionTap < tapped.addingTimeInterval(-0.1) else { return }
            if cardWasOpen {
                withAnimation(.easeOut(duration: 0.2)) { definition = nil }
            } else if forward {
                pager.goToNext(animated: !reduceMotion)
            } else {
                pager.goToPrevious(animated: !reduceMotion)
            }
        }
    }

    private var definitionOverlay: some View {
        VStack {
            Spacer()
            if let definition {
                DefinitionCard(term: definition) {
                    withAnimation(.easeOut(duration: 0.2)) { self.definition = nil }
                }
            } else if !definitionHintSeen, !isExternalCoverPresented, !pager.isAnimating,
                      !marks(forVerse: pager.selectedIndex).isEmpty {
                DefinitionHint { withAnimation { definitionHintSeen = true } }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 86) // clear of the toolbar
    }
}

// MARK: - Guidance search
extension VerseView {
    /// `need` is known up front for the emotion wheel and color picker; typed text is sorted while
    /// the search runs.
    private func runGuidanceSearch(text: String, need: GuidanceNeed? = nil) {
        showGuidanceSheet = false
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let origin = pager.selectedIndex
        session = nil
        definition = nil
        wheel.hide()
        // Page away immediately; the result pages back in
        pager.animateAway()
        Task {
            if let match = await guidance.findVerse(for: trimmed) {
                session = LessonSession(lessonIndex: match.lessonIndex, landingOn: match.verse,
                                        units: VerseLessonMap.units(at: match.lessonIndex))
                let started = session
                pager.navigate(to: match.verse)
                // The verse needn't wait for this: it is only used once the lesson is finished.
                let sorted: GuidanceNeed? = if let need { need } else { await GuidanceNeedSorter.need(for: trimmed) }
                if session == started { session?.need = sorted }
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
        let onQuery: ((String, GuidanceNeed?) -> Void)?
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
                        EmotionWheelView(roots: nodes) { query, need in
                            onQuery?(query, need)
                        }
                    }
                }
            }
        }
    }
}
