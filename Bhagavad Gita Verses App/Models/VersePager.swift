import SwiftUI

/// Position and transitions of the full-screen verse pager.
///
/// Pages are identified by global verse index. While a lesson is being read, its explanation is one
/// more page, after the lesson's last verse. `onSettle` reports the verse a transition ended on.
@MainActor
@Observable
final class VersePager {
    /// The page that isn't a verse.
    static let explanationPage = -1

    let verseCount: Int
    /// The verse the explanation follows, during a lesson.
    var explanationFollows: Int?
    /// Whether the reader is on the explanation. `selectedIndex` is then still the verse before it.
    private(set) var isOnExplanation = false
    /// Bound to the scroll view.
    var scrollPosition: Int?
    private(set) var selectedIndex: Int
    private(set) var opacity: CGFloat = 0
    private(set) var isAnimating = false

    @ObservationIgnored var onSettle: (Int) -> Void = { _ in }
    /// Where to go once the running transition ends (see `navigate(to:)`).
    @ObservationIgnored private var pendingTarget: Int?

    private static let duration: Double = 0.8
    private static let extraOpacityDuration: Double = 0.1
    private static let pagesAway = 7
    /// Paged away and faded out, with nowhere to go yet. `isAnimating` stays true.
    @ObservationIgnored private var isWaiting = false
    /// Reduce Motion: `leave` and the way back fade without paging.
    @ObservationIgnored private var fadesOnly = false

    enum Approach {
        /// Start a few pages past the target and page back to it (the launch animation).
        case fromAhead
        /// Start a few pages before the target and page forward to it.
        case fromBehind
    }

    init(verseCount: Int, index: Int) {
        self.verseCount = verseCount
        self.selectedIndex = index
        self.scrollPosition = index
    }

    var pages: [Int] {
        guard !isAnimating, let last = explanationFollows, last < verseCount else { return Array(0..<verseCount) }
        return Array(0...last) + [Self.explanationPage] + Array((last + 1)..<verseCount)
    }

    /// Jumps without a transition.
    func jump(to index: Int) {
        isOnExplanation = false
        selectedIndex = index
        scrollPosition = index
    }

    /// The user paged to a verse, or to the explanation.
    func didScroll(to page: Int) {
        isOnExplanation = page == Self.explanationPage
        if !isOnExplanation { selectedIndex = page }
    }

    /// Taps slide the page like a swipe does, so the lesson wheel moves with it.
    func goToPrevious(animated: Bool = true) {
        turn(by: -1, animated: animated)
    }

    func goToNext(animated: Bool = true) {
        turn(by: 1, animated: animated)
    }

    private func turn(by step: Int, animated: Bool) {
        let pages = pages
        guard let here = pages.firstIndex(of: isOnExplanation ? Self.explanationPage : selectedIndex),
              pages.indices.contains(here + step) else { return }
        withAnimation(animated ? .smooth(duration: 0.45) : nil) { scrollPosition = pages[here + step] }
    }

    /// Goes to a verse now, or as soon as the running transition ends. Links and search results
    /// can arrive mid-transition and must not be dropped.
    func navigate(to target: Int, approach: Approach = .fromAhead) {
        if isWaiting {
            isWaiting = false
            comeBack(to: target, approach: approach)
        } else if isAnimating {
            pendingTarget = target
        } else {
            animate(to: target, approach: approach)
        }
    }

    /// Pages away faster and faster while fading out, then stays hidden until the next
    /// `navigate(to:)`, which pages onto its verse while fading back in.
    func leave(reduceMotion: Bool = false) {
        guard verseCount > 0, !isAnimating else { return }
        leaveExplanation()
        isAnimating = true
        fadesOnly = reduceMotion
        let away = selectedIndex >= Self.pagesAway ? selectedIndex - Self.pagesAway : min(selectedIndex + Self.pagesAway, verseCount - 1)
        // Its own transaction, so the scroll starts from the verse
        DispatchQueue.main.async {
            withAnimation(.easeIn(duration: Self.duration)) {
                self.opacity = 0
                if !reduceMotion { self.scrollPosition = away }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration) {
                if let target = self.pendingTarget {
                    self.pendingTarget = nil
                    self.comeBack(to: target, approach: .fromAhead)
                } else {
                    self.isWaiting = true
                }
            }
        }
    }

    private func comeBack(to target: Int, approach: Approach) {
        isAnimating = false
        guard fadesOnly else { return animate(to: target, approach: approach) }
        jump(to: target)
        withAnimation(.easeInOut(duration: Self.duration)) { opacity = 1 }
        onSettle(target)
    }

    private func animate(to target: Int, approach: Approach) {
        let duration = Self.duration
        guard verseCount > 0 else { return }
        let pages = 5
        let start = approach == .fromAhead ? min(target + pages, verseCount - 1) : max(target - pages, 0)
        guard start != target else {
            // Already at that end of the book: nothing to page through
            withAnimation(.easeInOut(duration: Self.duration)) { opacity = 1 }
            jump(to: target)
            onSettle(target)
            return
        }
        leaveExplanation()
        isAnimating = true
        // Phase 1: jump past the target without animation
        DispatchQueue.main.async {
            var txn = Transaction()
            txn.disablesAnimations = true
            withTransaction(txn) { self.scrollPosition = start }
            // Phase 2: animate back to it
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                withAnimation(.spring(duration: duration, bounce: 0.15)) {
                    self.scrollPosition = target
                }
                withAnimation(.easeInOut(duration: duration + Self.extraOpacityDuration)) {
                    self.opacity = 1
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + duration + Self.extraOpacityDuration) {
                    self.settle(on: target)
                }
            }
        }
    }

    /// The explanation's page goes away during a transition, so start from the verse before it.
    private func leaveExplanation() {
        guard isOnExplanation else { return }
        var txn = Transaction()
        txn.disablesAnimations = true
        withTransaction(txn) { jump(to: selectedIndex) }
    }

    private func settle(on index: Int) {
        isOnExplanation = false
        selectedIndex = index
        onSettle(index)
        isAnimating = false
        if let next = pendingTarget {
            pendingTarget = nil
            navigate(to: next)
        }
    }
}
