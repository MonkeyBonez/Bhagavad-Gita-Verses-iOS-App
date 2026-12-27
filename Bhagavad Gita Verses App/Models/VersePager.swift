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

    /// Pages backwards while fading out. Follow with `navigate(to:)`, which fades back in.
    func animateAway(pages: Int = 7) {
        guard verseCount > 0, !isAnimating else { return }
        let destination = max(selectedIndex - pages, 0)
        guard destination != selectedIndex else { return }
        isAnimating = true
        opacity = 1
        // Separate transactions to ensure the scroll commits on the first call
        DispatchQueue.main.async {
            withAnimation(.easeIn(duration: Self.duration)) {
                self.opacity = 0
                self.scrollPosition = destination
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration) { self.settle(on: destination) }
        }
    }

    private func animate(to target: Int, approach: Approach) {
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
                withAnimation(.spring(duration: Self.duration, bounce: 0.15)) {
                    self.scrollPosition = target
                }
                withAnimation(.easeInOut(duration: Self.duration + Self.extraOpacityDuration)) {
                    self.opacity = 1
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration + Self.extraOpacityDuration) {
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
