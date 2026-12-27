import SwiftUI

/// Position and transitions of the full-screen verse pager.
///
/// Pages are global verse indices. `onSettle` reports the page a transition ended on.
@MainActor
@Observable
final class VersePager {
    let verseCount: Int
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
    /// Searching: how faint the turning pages are, and how long each takes.
    private static let flippingOpacity: CGFloat = 0.2
    private static let flipDuration: Double = 0.3
    private static let minimumFlips = 3
    private static let slowLandingDuration: Double = 1.6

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

    /// Jumps without a transition.
    func jump(to index: Int) {
        selectedIndex = index
        scrollPosition = index
    }

    /// The user paged to a verse.
    func didScroll(to index: Int) {
        selectedIndex = index
    }

    /// Taps slide the page like a swipe does, so the lesson wheel moves with it.
    func goToPrevious(animated: Bool = true) {
        if selectedIndex > 0 { turn(to: selectedIndex - 1, animated: animated) }
    }

    func goToNext(animated: Bool = true) {
        if selectedIndex + 1 < verseCount { turn(to: selectedIndex + 1, animated: animated) }
    }

    private func turn(to index: Int, animated: Bool) {
        withAnimation(animated ? .smooth(duration: 0.45) : nil) { scrollPosition = index }
    }

    /// Goes to a verse now, or as soon as the running transition ends. Links and search results
    /// can arrive mid-transition and must not be dropped.
    func navigate(to target: Int, approach: Approach = .fromAhead) {
        if isAnimating {
            pendingTarget = target
        } else {
            animate(to: target, approach: approach)
        }
    }

    /// Keeps turning faint pages while a verse is being looked for, however long that takes. The next
    /// `navigate(to:)` ends it: the pages fade out, then fade back in slowing down onto the verse.
    func flipUntilNavigated(reduceMotion: Bool = false) {
        guard verseCount > 1, !isAnimating else { return }
        isAnimating = true
        withAnimation(.easeInOut(duration: 0.5)) { opacity = Self.flippingOpacity }
        Task {
            var page = selectedIndex
            var turned = 0
            // A few pages at least, so a quick answer doesn't look like a glitch.
            while pendingTarget == nil || turned < Self.minimumFlips {
                page = await flip(from: page, reduceMotion: reduceMotion)
                turned += 1
            }
            withAnimation(.easeOut(duration: Self.flipDuration * 2)) { opacity = 0 }
            for _ in 0..<2 { page = await flip(from: page, reduceMotion: reduceMotion) }
            guard let target = pendingTarget else { return }
            pendingTarget = nil
            isAnimating = false
            if reduceMotion {
                jump(to: target)
                withAnimation(.easeInOut(duration: Self.duration)) { opacity = 1 }
                onSettle(target)
            } else {
                animate(to: target, approach: .fromAhead, slowly: true)
            }
        }
    }

    /// Turns one page back, going round to the end of the book from its start.
    private func flip(from page: Int, reduceMotion: Bool) async -> Int {
        var page = page
        if !reduceMotion {
            if page == 0 {
                page = verseCount - 1
                scrollPosition = page
                try? await Task.sleep(for: .milliseconds(50))
            }
            page -= 1
            withAnimation(.linear(duration: Self.flipDuration)) { scrollPosition = page }
        }
        try? await Task.sleep(for: .seconds(Self.flipDuration))
        return page
    }

    private func animate(to target: Int, approach: Approach, slowly: Bool = false) {
        let duration = slowly ? Self.slowLandingDuration : Self.duration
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
        isAnimating = true
        // Phase 1: jump past the target without animation
        DispatchQueue.main.async {
            var txn = Transaction()
            txn.disablesAnimations = true
            withTransaction(txn) { self.scrollPosition = start }
            // Phase 2: animate back to it
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                withAnimation(slowly ? .timingCurve(0.15, 0.6, 0.2, 1, duration: duration) : .spring(duration: duration, bounce: 0.15)) {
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

    private func settle(on index: Int) {
        selectedIndex = index
        onSettle(index)
        isAnimating = false
        if let next = pendingTarget {
            pendingTarget = nil
            navigate(to: next)
        }
    }
}
