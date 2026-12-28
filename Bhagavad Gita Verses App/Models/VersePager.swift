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

    /// A tap turned to this place in `pages`. The scroll view doesn't always report a page it was
    /// moved to, so this says it for it.
    func didTurn(to position: Int) {
        let pages = pages
        guard pages.indices.contains(position) else { return }
        scrollPosition = pages[position]
        didScroll(to: pages[position])
    }

    /// Turns the page without sliding it (see `PageTurner`).
    func go(by step: Int) {
        let pages = pages
        guard let here = pages.firstIndex(of: isOnExplanation ? Self.explanationPage : selectedIndex),
              pages.indices.contains(here + step) else { return }
        scrollPosition = pages[here + step]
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
                // Fade first. Started after the page change, the fade was dropped once a page had been
                // covering the verses, and they popped in at the end.
                withAnimation(.easeInOut(duration: duration + Self.extraOpacityDuration)) {
                    self.opacity = 1
                }
                withAnimation(.spring(duration: duration, bounce: 0.15)) {
                    self.scrollPosition = target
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

/// Turns the page for a tap by moving the scroll view itself, exactly as a finger would. Animating
/// `scrollPosition` instead lets the scroll view drop the page being left, and a second tap or a touch
/// while the page moves could turn it twice or not at all.
@MainActor
final class PageTurner {
    weak var scrollView: UIScrollView?
    private var ticker: FrameTicker?
    /// The page a running turn ends on.
    private var target: Int?

    private static let duration = 0.45

    var isTurning: Bool { target != nil }
    /// A swipe is under way, or its page is still sliding into place.
    var isSwiping: Bool { scrollView.map { $0.isDragging || $0.isDecelerating } ?? false }

    /// The page to turn to: one from the page at rest, or from the one a running turn ends on.
    nonisolated static func destination(from position: Double, turningTo target: Int?, step: Int, pageCount: Int) -> Int? {
        let page = (target ?? Int(position.rounded())) + step
        return (0..<pageCount).contains(page) ? page : nil
    }

    /// False when there is no scroll view to move.
    func turn(by step: Int, pageCount: Int, onEnd: @escaping (_ page: Int) -> Void) -> Bool {
        guard let scrollView, scrollView.bounds.width > 0 else { return false }
        let width = scrollView.bounds.width, start = scrollView.contentOffset.x
        guard let page = Self.destination(from: start / width, turningTo: target, step: step, pageCount: pageCount) else { return true }
        let wasMoving = isTurning, end = CGFloat(page) * width
        stop()
        target = page
        // A touch on a moving page would nudge it and leave it off center.
        scrollView.isScrollEnabled = false
        var time = 0.0
        ticker = FrameTicker { [weak self, weak scrollView] seconds in
            guard let self, let scrollView else { self?.stop(); return }
            time += seconds
            let t = min(time / Self.duration, 1)
            scrollView.contentOffset.x = start + (end - start) * (wasMoving ? 1 - pow(1 - t, 3) : ease(t))
            if t == 1 {
                self.stop()
                onEnd(page)
            }
        }
        return true
    }

    func stop() {
        ticker?.stop()
        ticker = nil
        if isTurning { scrollView?.isScrollEnabled = true }
        target = nil
    }
}

/// Finds the scroll view it is placed in.
struct ScrollViewFinder: UIViewRepresentable {
    let onFind: (UIScrollView) -> Void

    final class Probe: UIView {
        var onFind: ((UIScrollView) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            var view = superview
            while let here = view, !(here is UIScrollView) { view = here.superview }
            if let found = view as? UIScrollView { onFind?(found) }
        }
    }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.onFind = onFind
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {}
}

/// Calls back on every frame with the seconds since the last one.
@MainActor
final class FrameTicker: NSObject {
    private var link: CADisplayLink?
    private var last: CFTimeInterval?
    private let onFrame: (Double) -> Void

    init(onFrame: @escaping (Double) -> Void) {
        self.onFrame = onFrame
        super.init()
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    func stop() { link?.invalidate() }

    @objc private func tick(_ link: CADisplayLink) {
        // A long gap means the app was busy or away; don't leap across it.
        onFrame(min(last.map { link.timestamp - $0 } ?? link.duration, 0.05))
        last = link.timestamp
    }
}
