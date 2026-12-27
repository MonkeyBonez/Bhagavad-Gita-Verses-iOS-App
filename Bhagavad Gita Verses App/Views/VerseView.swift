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
    /// The lesson being read. Only the weekly verse and guidance start one, so only they end in an explanation.
    @State private var session: LessonSession?
    @AppStorage(DefaultsKeys.lessonEnding, store: SharedDefaults.defaults) private var ending = LessonEnding.page
    @State private var explanationSheetHeight = CGFloat(0)
    @State private var safeAreaBottom = CGFloat(0)
    /// The pager's height, between the safe areas.
    @State private var pageHeight = CGFloat(0)
    @State private var wheel = LessonWheel()
    @State private var definition: GlossaryTerm?
    @State private var lastDefinitionTap = Date.distantPast
    /// When a drag last started or ended. A short drag is also reported as a tap.
    @State private var lastDrag = Date.distantPast
    @State private var scrollPhase = ScrollPhase.idle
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
            shareButtonView
        }
        .foregroundStyle(foregroundColor)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .modifier(HiddenUnderSheet(wheel: wheel, sheetPosition: ending == .sheet ? session?.explanationPosition : nil))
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
            Section("Test build: end of a lesson") {
                Picker("End of a lesson", selection: $ending) {
                    Text("1. Sheet rises").tag(LessonEnding.sheet)
                    Text("2. Next page").tag(LessonEnding.page)
                }
                Button("Start weekly verse again") { viewModel.setToVerseOfDay() }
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
                            begin(nil)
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
    
    @ViewBuilder
    private func page(_ id: Int) -> some View {
        if id == VersePager.explanationPage { explanationPage } else { quotePage(globalIndex: id) }
    }

    private func quotePage(globalIndex: Int) -> some View {
        GeometryReader { geo in
            let dx = geo.frame(in: .named("scroll")).midX - screenWidth / 2
            // The explanation's page draws this verse standing still while the sheet rises over it.
            let isUnderSheet = ending == .sheet && dx < -0.5 && pager.explanationFollows == globalIndex && !pager.isAnimating
            verseContent(globalIndex: globalIndex, dx: dx)
                .opacity(isUnderSheet ? 0 : 1)
        }
        .containerRelativeFrame(.horizontal)
        .id(globalIndex)
    }

    /// `dx` is how far the page is from the middle of the screen.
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
            let colors = PageColors(colorScheme, isBookmarked: viewModel.bookmarked)
            let belowWheel = LessonWheel.topPadding + wheelDiameter + LessonWheel.gap
            GeometryReader { geo in
                switch ending {
                case .page:
                    ExplanationPage(explanation: explanation, colors: colors, top: belowWheel, bottom: 100,
                                    onDefine: showDefinition)
                case .sheet:
                    // Coming in, the page stands still and only the sheet moves; going on, the verse
                    // leaves with the page and the sheet sinks where it is.
                    let dx = geo.frame(in: .named("scroll")).minX
                    let down = min(abs(dx) / max(geo.size.width, 1), 1)
                    let isShowing = abs(dx) < geo.size.width - 0.5 // not while an earlier page is turning
                    let maxHeight = max(geo.size.height - belowWheel, 0)
                    ZStack(alignment: .bottom) {
                        verseContent(globalIndex: session.verses.upperBound, dx: min(dx, 0))
                            .offset(x: -max(dx, 0))
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                            .opacity(isShowing ? 1 : 0)
                        ExplanationSheet(explanation: explanation, colors: colors, maxHeight: maxHeight,
                                         bottomInset: safeAreaBottom, height: $explanationSheetHeight,
                                         onDefine: showDefinition,
                                         onClose: { pager.goToPrevious(animated: !reduceMotion) })
                            .offset(x: -dx, y: down * ((explanationSheetHeight > 0 ? explanationSheetHeight : maxHeight) + safeAreaBottom + 20))
                            .opacity(isShowing ? 1 : 0)
                    }
                }
            }
            .containerRelativeFrame(.horizontal)
            .id(VersePager.explanationPage)
        }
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
                    ForEach(pager.pages, id: \.self) { page($0) }
                }
                .scrollTargetLayout()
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
            .scrollClipDisabled() // the sheet's paper runs to the bottom of the screen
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
                guard !pager.isAnimating, session != nil else { return }
                if phase == .idle {
                    readerSettled()
                } else {
                    wheel.stopSpinning()
                    wheel.show()
                }
            }
            .opacity(pager.opacity)
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear {
                            screenWidth = geometry.size.width
                            pageHeight = geometry.size.height
                            safeAreaBottom = geometry.safeAreaInsets.bottom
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
            if isExternalCoverPresented || showGuidanceSheet || showingEmotionWheel || showingColorPicker || showingBookmarkList { return }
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
                wheel.arrive()
                wheel.showBriefly()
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
    /// Begins the weekly verse's lesson, if that is what the app is opening on.
    private func startLesson() {
        definition = nil
        guard viewModel.isWeeklyVerse else { return begin(nil) }
        let verse = viewModel.quote
        begin(VerseLessonMap.index(chapter: verse.chapterNumber, verse: verse.verseNumber).flatMap {
            LessonSession(lessonIndex: $0, landingOn: viewModel.currentGlobalIndex, units: VerseLessonMap.units(at: $0))
        })
    }

    /// Puts a lesson in the pager, with its explanation after its last verse, or takes the last one out.
    private func begin(_ lesson: LessonSession?) {
        wheel.reset()
        session = lesson.flatMap { explanation(for: $0) == nil ? nil : $0 }
        pager.explanationFollows = session?.verses.upperBound
    }

    /// The page came to rest. Nothing is decided mid-swipe, because the reader may still turn back.
    private func readerSettled() {
        guard let session else { return }
        if pager.isOnExplanation {
            wheel.show()
            if !reduceMotion { wheel.spin() }
        } else if session.verses.contains(pager.selectedIndex) {
            wheel.showBriefly()
        } else {
            begin(nil)
        }
    }

    private var wheelDiameter: CGFloat { LessonWheel.diameter(screenHeight: screenHeight) }

    /// Space to leave for the wheel above a lesson's verses.
    private func wheelClearance(forVerse index: Int) -> CGFloat {
        guard let session, session.verses.contains(index) else { return 0 }
        return LessonWheel.topPadding + wheelDiameter + LessonWheel.gap - 25 // the page's own padding
    }

    private func explanation(for session: LessonSession) -> LessonExplanation? {
        LessonExplanation(lesson: VerseLessonMap.lesson(at: session.lessonIndex),
                          why: VerseLessonMap.why(at: session.lessonIndex),
                          reference: reference(VerseLessonMap.units(at: session.lessonIndex)),
                          need: session.need)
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
    private func turnPage(tappedAt location: CGPoint) {
        let forward = location.x >= screenWidth / 2
        let tapped = Date()
        let cardWasOpen = definition != nil
        let wasDragging = scrollPhase == .interacting
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            let recent = tapped.addingTimeInterval(-0.1)
            guard !wasDragging, lastDrag < recent, lastDefinitionTap < recent else { return }
            if cardWasOpen {
                withAnimation(.easeOut(duration: 0.2)) { definition = nil }
            } else if pager.isOnExplanation, ending == .sheet {
                // The verse above the sheet closes it, and so does the handle; the rest is for reading.
                if location.y < pageHeight - explanationSheetHeight + ExplanationSheet.handleHeight { pager.goToPrevious(animated: !reduceMotion) }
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
                DefinitionCard(term: definition, isBookmarked: viewModel.bookmarked) {
                    withAnimation(.easeOut(duration: 0.2)) { self.definition = nil }
                }
            } else if !definitionHintSeen, !isExternalCoverPresented, !pager.isAnimating, !pager.isOnExplanation,
                      !marks(forVerse: pager.selectedIndex).isEmpty {
                DefinitionHint(isBookmarked: viewModel.bookmarked) { withAnimation { definitionHintSeen = true } }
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
        definition = nil
        // Faint pages turn until the search is done, then slow down onto its verse
        pager.flipUntilNavigated(reduceMotion: reduceMotion)
        begin(nil)
        Task {
            if let match = await guidance.findVerse(for: trimmed) {
                begin(LessonSession(lessonIndex: match.lessonIndex, landingOn: match.verse,
                                    units: VerseLessonMap.units(at: match.lessonIndex)))
                pager.navigate(to: match.verse)
                // The verse needn't wait for this: it is only used once the lesson is finished.
                let sorted: GuidanceNeed? = if let need { need } else { await GuidanceNeedSorter.need(for: trimmed) }
                if session?.lessonIndex == match.lessonIndex { session?.need = sorted }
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
