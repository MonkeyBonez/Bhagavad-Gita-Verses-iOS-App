import SwiftUI
import UIKit

struct VerseView: View {
    @State var viewModel: QuoteModel
    @Binding var isExternalCoverPresented: Bool
    
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.scenePhase) var scenePhase
    
    @State var screenWidth = CGFloat(0)
    @State var screenHeight = CGFloat(0)
    
    @State private var pager: VersePager
    // Guidance sheet state
    @State private var showGuidanceSheet: Bool = false
    @State private var showingEmotionWheel: Bool = false
    @State private var showingColorPicker: Bool = false
    @State private var showingBookmarkList: Bool = false
    @State private var showingExplanation: Bool = false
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
        .sheet(isPresented: $showingExplanation) {
            let v = viewModel.quote
            VerseExplanationSheet(chapter: v.chapterNumber, verse: v.verseNumber,
                                  verseText: v.text,
                                  lesson: VerseLessonMap.lesson(chapter: v.chapterNumber,
                                                                verse: v.verseNumber),
                                  lessonContext: VerseLessonMap.lessonContext(chapter: v.chapterNumber,
                                                                              verse: v.verseNumber),
                                  lessonWhy: VerseLessonMap.lessonWhy(chapter: v.chapterNumber,
                                                                      verse: v.verseNumber))
        }
    }

    private var explainButtonView: some View {
        AnimatedTap(content: {
            actionIcon(systemName: "quote.bubble")
        }, onTap: {
            showingExplanation = true
        })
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

    #if DEBUG
    /// One row of the debug backend picker: sets (or clears, for `nil`) the explainer override
    /// and shows a checkmark for the current selection. Read at menu-open time.
    @ViewBuilder private func debugBackendButton(_ label: String, _ value: String?) -> some View {
        debugDefaultsRow(label, key: DefaultsKeys.explainerBackendOverride, value: value)
    }

    /// One row of the debug prompt-style picker (nil = lesson-first default).
    @ViewBuilder private func debugPromptStyleButton(_ label: String, _ value: String?) -> some View {
        debugDefaultsRow(label, key: DefaultsKeys.explainerPromptStyle, value: value)
    }

    /// Shared row: writes `value` under `key` in the App Group (removes on nil) with a
    /// checkmark on the current selection.
    @ViewBuilder private func debugDefaultsRow(_ label: String, key: String, value: String?) -> some View {
        let current = SharedDefaults.defaults.string(forKey: key)
        Button {
            if let value {
                SharedDefaults.defaults.set(value, forKey: key)
            } else {
                SharedDefaults.defaults.removeObject(forKey: key)
            }
        } label: {
            Label(label, systemImage: current == value ? "checkmark.circle.fill" : "circle")
        }
    }
    #endif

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
            // On-device A/B for the explanation backend (see ExplainerTier). Takes effect the
            // next time an explanation sheet is opened. Not compiled into release builds.
            Section("Explainer backend (debug)") {
                debugBackendButton("Auto (device tier)", nil)
                debugBackendButton("Llama-3.2-3B", "3b")
                debugBackendButton("Stub (lesson only)", "stub")
            }
            // Prompt framing A/B (see ExplanationPromptStyle). Lesson-first is the default:
            // "what's the lesson and how does it meet your moment" — no battlefield retelling.
            Section("Explainer prompt (debug)") {
                debugPromptStyleButton("Lesson-first (default)", nil)
                debugPromptStyleButton("Verse-first (story context)", "verse")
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
            EmotionWheelContainerView(isBookmarked: viewModel.bookmarked, onQuery: { query in
                showingEmotionWheel = false
                runGuidanceSearch(text: query)
            })
        }
        .fullScreenCover(isPresented: $showingColorPicker) {
            ColorPickerSheetView(initialColor: colorScheme == .light ? AppColors.lightPeacock : AppColors.lavender,
                                 onPick: { _ in showingColorPicker = false },
                                 onClose: { showingColorPicker = false },
                                 onSubmitQuery: { query in
                                     showingColorPicker = false
                                     runGuidanceSearch(text: query)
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
            VStack(spacing: 16) {
                Text(verse.text)
                    .font(.custom(Fonts.verseFontName, size: 30))
                    .minimumScaleFactor(20/30)
                    .multilineTextAlignment(.center)
                quoteFooterView(quote: verse)
                    .offset(x: -dx)
                    .opacity(opacity)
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
                        if value.location.x < screenWidth / 2 {
                            pager.goToPrevious()
                        } else {
                            pager.goToNext()
                        }
                    }
            )
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .coordinateSpace(.named("scroll"))
            .scrollPosition(id: $pager.scrollPosition, anchor: .center)
            .opacity(pager.opacity)
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear {
                            screenWidth = geometry.size.width
                            screenHeight = geometry.size.height
                        }
                }
            )
            .onChange(of: pager.scrollPosition) { _, newValue in
                guard !pager.isAnimating, let newValue else { return }
                pager.didScroll(to: newValue)
                viewModel.setCurrentByGlobalIndex(newValue)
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
            
        }
        .allowsHitTesting(!pager.isAnimating)
        .onChange(of: scenePhase) { oldPhase, newPhase in
            viewModel.scenePhaseChange(from: oldPhase, to: newPhase)
            // Do not dismiss presentations while guidance covers are shown
            if isExternalCoverPresented || showGuidanceSheet || showingEmotionWheel || showingColorPicker || showingBookmarkList || showingExplanation { return }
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
            showingExplanation = false
            pager.navigate(to: viewModel.currentGlobalIndex)
        }
        .onChange(of: isExternalCoverPresented) { oldValue, newValue in
            // When an external cover (onboarding) is dismissed, run intro animation once
            if oldValue == true && newValue == false {
                pager.navigate(to: viewModel.currentGlobalIndex)
            }
        }
        .onAppear {
            pager.onSettle = { [viewModel] in viewModel.setCurrentByGlobalIndex($0) }
            // Skip intro when an external cover (onboarding) is active
            if !isExternalCoverPresented {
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

// MARK: - Guidance search
extension VerseView {
    private func runGuidanceSearch(text: String) {
        showGuidanceSheet = false
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let origin = pager.selectedIndex
        // Page away immediately; the result pages back in
        pager.animateAway()
        Task {
            if let target = await guidance.findVerse(for: trimmed) {
                pager.navigate(to: target)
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
        let onQuery: ((String) -> Void)?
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
                        EmotionWheelView(roots: nodes) { query in
                            onQuery?(query)
                        }
                    }
                }
            }
        }
    }
}
