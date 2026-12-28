import SwiftUI

/// Where the verse pager is scrolled to, whether the lesson wheel is showing, and how far it has
/// opened onto the explanation.
///
/// Kept out of `VerseView`'s own state so that a swipe redraws only the wheel on each frame.
@MainActor
@Observable
final class LessonWheel {
    /// Scroll position in pages; 12.4 is 40% of the way from verse index 12 to 13.
    var position: Double = 0 { didSet { follow() } }
    /// Glides after `position` once the wheel has opened, so that a quick swipe doesn't rush the
    /// whole zoom into its last moments. Until then the two are the same.
    private(set) var followed: Double = 0
    @ObservationIgnored private var speed = 0.0
    @ObservationIgnored private var ticker: FrameTicker?
    private(set) var isVisible = false
    /// When the lesson's first verse arrived, which fills the first step.
    private(set) var arrivedAt: Date?
    @ObservationIgnored private var fade: Task<Void, Never>?
    /// How long it takes to appear: slowly on a page the app opened, quickly under the reader's finger.
    private(set) var fadeInTime = 0.15
    /// Goes up each time the pager comes to rest on a verse the app opened.
    private(set) var landings = 0
    /// The app is still on its way to a verse, so the wheel stays hidden. True from `reset`, before
    /// the pages even start to move, until they stop or the reader starts swiping.
    @ObservationIgnored private(set) var isLanding = false
    @ObservationIgnored private var landing: Task<Void, Never>?

    func show(over time: Double = 0.15) {
        fade?.cancel()
        if !isVisible {
            fadeInTime = time
            isVisible = true
        }
    }

    /// Waits until the pages have really stopped. The pager goes by a timer, which at launch runs
    /// out while they are still moving.
    func land() {
        landing?.cancel()
        isLanding = true
        landing = Task {
            var last = position, still = 0
            while still < 5 {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
                still = position == last && abs(position - position.rounded()) < 0.01 ? still + 1 : 0
                last = position
            }
            isLanding = false
            landings += 1
        }
    }

    /// The reader started swiping first.
    func stopLanding() {
        landing?.cancel()
        isLanding = false
    }

    /// Shows the wheel, then lets it fade once the reader has had a moment to see it.
    func showBriefly() {
        show()
        fade = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { isVisible = false }
        }
    }

    func hide() {
        fade?.cancel()
        isVisible = false
    }

    /// A new lesson: gone at once, empty until its first verse arrives, and closed.
    func reset() {
        landing?.cancel()
        isLanding = true
        var now = Transaction()
        now.disablesAnimations = true
        withTransaction(now) { hide() }
        arrivedAt = nil
        setOpening(0)
    }

    func arrive() {
        if arrivedAt == nil { arrivedAt = Date() }
    }

    /// Back before the lesson's first verse, so its first step fills again on the next arrival.
    func leaveStart() { arrivedAt = nil }

    func arrived(at date: Date, reduceMotion: Bool) -> Double {
        guard let arrivedAt else { return 0 }
        return reduceMotion ? 1 : ease(date.timeIntervalSince(arrivedAt) / 0.7)
    }

    // MARK: Following the finger

    /// About how long the wheel takes to catch up, in seconds.
    nonisolated static let followTime = 0.7

    private func follow() {
        guard hasOpened else { return catchUp() }
        guard ticker == nil, followed != position else { return }
        ticker = FrameTicker { [weak self] in self?.glide(for: $0) }
    }

    private func catchUp() {
        ticker?.stop()
        ticker = nil
        speed = 0
        if followed != position { followed = position }
    }

    func glide(for seconds: Double) {
        (followed, speed) = Self.glide(from: followed, speed: speed, to: position, seconds: seconds)
        if abs(followed - position) < 0.001, abs(speed) < 0.01 { catchUp() }
    }

    /// A spring that never overshoots a target standing still.
    nonisolated static func glide(from value: Double, speed: Double, to target: Double, seconds: Double) -> (Double, Double) {
        let rate = 2 * Double.pi / followTime, away = value - target
        let push = (speed + rate * away) * seconds, left = exp(-rate * seconds)
        return (target + (away + push) * left, (speed - rate * push) * left)
    }

    // MARK: Opening

    /// On the explanation the wheel spins once in the middle of the screen, then opens through its
    /// center onto the page.
    nonisolated static let spinTime = 1.0
    nonisolated static let openTime = 1.1

    /// Seconds of the opening already played, up to `runningSince`.
    private var played = 0.0
    /// Nil while nothing plays: a swipe pauses the opening.
    private var runningSince: Date?
    @ObservationIgnored private var end: Task<Void, Never>?

    var isOpening: Bool { runningSince != nil }
    /// It has opened once in this lesson. From then on it opens and closes with the reader's finger.
    var hasOpened: Bool { played >= Self.spinTime + Self.openTime }

    func openingSeconds(at date: Date) -> Double {
        played + (runningSince.map { max(date.timeIntervalSince($0), 0) } ?? 0)
    }

    private func setOpening(_ seconds: Double) {
        end?.cancel()
        runningSince = nil
        played = seconds
    }

    func startOpening() {
        guard !hasOpened, runningSince == nil else { return }
        runningSince = Date()
        end = Task {
            try? await Task.sleep(for: .seconds(Self.spinTime + Self.openTime - played))
            if !Task.isCancelled { finishOpening() }
        }
    }

    func pauseOpening() {
        if isOpening { setOpening(openingSeconds(at: Date())) }
    }

    /// From here on it opens and closes with the finger.
    func finishOpening() { setOpening(Self.spinTime + Self.openTime) }

    /// Off the explanation, on either side. An opening that was cut short starts over next time.
    func closeUnlessOpened() {
        if !hasOpened { setOpening(0) }
    }

    /// A tap during the spin goes straight to the opening. False when there is nothing to hurry.
    func hurryOpening() -> Bool {
        guard !hasOpened else { return false }
        if openingSeconds(at: Date()) < Self.spinTime {
            setOpening(Self.spinTime)
            startOpening()
        }
        return true
    }

    func phase(explanationAt explanation: Double, at date: Date, reduceMotion: Bool) -> WheelPhase {
        WheelPhase(offset: offset(from: explanation), seconds: openingSeconds(at: date), hasOpened: hasOpened, reduceMotion: reduceMotion)
    }

    /// Going on past the explanation only fades it under the next verse, which has to keep up with the finger.
    private func offset(from explanation: Double) -> Double {
        position > explanation ? position - explanation : min(followed - explanation, 0)
    }

    // MARK: Size

    /// iPhone 16 Pro and taller have room for the larger wheel without moving most verses.
    nonisolated static func diameter(screenHeight: CGFloat) -> CGFloat { screenHeight >= 874 ? 130 : 96 }
    /// From the top safe area to the wheel, and from the wheel to the verse.
    nonisolated static let topPadding: CGFloat = 10
    nonisolated static let gap: CGFloat = 22
}

/// Slow at both ends; 0 and 1 outside them.
nonisolated func ease(_ x: Double) -> Double {
    let t = min(max(x, 0), 1)
    return t * t * (3 - 2 * t)
}

/// What the wheel and the explanation look like at one moment.
struct WheelPhase: Equatable {
    /// How much of the last step is filled.
    private(set) var fill = 0.0
    /// From its place above the verse (0) to the middle of the screen (1).
    private(set) var center = 0.0
    /// From there to its hub filling the screen.
    private(set) var open = 0.0
    private(set) var wheelOpacity = 1.0
    private(set) var pageOpacity = 0.0
    private(set) var pageScale = 1.0
    /// The verse under it, once it opens and closes with the finger.
    var verseOpacity: Double { 1 - ease(open / 0.45) }
    /// Degrees turned while waiting in the middle.
    private(set) var spin = 0.0
    /// The first time, the wheel stops in the middle to spin.
    private(set) var pausesInMiddle = true

    /// `offset` is how many pages the reader is past the explanation, negative before it.
    init(offset: Double, seconds: Double, hasOpened: Bool, reduceMotion: Bool) {
        let near = max(0, 1 - abs(offset))
        let isPast = offset > 0
        let fades = ease((near - 0.45) / 0.55)
        if reduceMotion || (hasOpened && isPast) {
            // Nothing grows or turns: the page fades, and before it the wheel fades in its place.
            fill = isPast ? 1 : ease(near)
            wheelOpacity = isPast ? 0 : ease((0.45 - near) / 0.45)
            pageOpacity = fades
        } else if hasOpened {
            fill = ease(near / 0.35)
            open = ease((near - 0.2) / 0.8)
            center = open
            pausesInMiddle = false
            pageOpacity = ease((open - 0.72) / 0.28)
            pageScale = 0.7 + 0.3 * open
        } else {
            let opened = ease((seconds - LessonWheel.spinTime) / LessonWheel.openTime)
            fill = isPast ? 1 : ease(near)
            center = fill
            open = opened * fill
            spin = Self.spin(after: seconds) * near
            pageOpacity = ease((open - 0.55) / 0.45) * fades
            pageScale = 0.7 + 0.3 * open
            if isPast { wheelOpacity = fades }
        }
    }

    /// A circle that slows over 1.8 seconds, so it is still settling as the wheel opens.
    static func spin(after seconds: Double) -> Double {
        let left = 1 - min(max(seconds / 1.8, 0), 1)
        return 360 * (1 - left * left * left)
    }

    /// Where the wheel is drawn, and its outer ring's radius.
    func place(diameter: CGFloat, topInset: CGFloat, in size: CGSize) -> (center: CGPoint, radius: CGFloat) {
        let small = LessonWheelView.ringRadius(diameter)
        let middle = pausesInMiddle ? size.width * 0.36 : small
        let large = 90 * hypot(size.width, size.height) / 2 * 1.15 / 15 // the hub is wider than the screen
        let restingY = topInset + LessonWheel.topPadding + diameter / 2
        return (CGPoint(x: size.width / 2, y: restingY + (size.height / 2 - restingY) * center),
                small * pow(middle / small, center) * pow(large / middle, open))
    }
}

/// Progress through a lesson: one rim step per verse and one for the explanation, filling as the
/// page turns, while the wheel turns by the same share of a circle and its spokes light as they
/// pass the top. Drawn on the whole screen, so that it can grow past its edges.
struct LessonWheelView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let wheel: LessonWheel
    let session: LessonSession
    let diameter: CGFloat
    let color: Color
    /// Height of the top safe area.
    let topInset: CGFloat
    /// The first step has finished filling, so nothing moves by itself until the opening.
    @State private var isSettled = false

    static func ringRadius(_ diameter: CGFloat) -> CGFloat { diameter / 2 / 1.17 }

    var body: some View {
        TimelineView(.animation(paused: !wheel.isOpening && (isSettled || wheel.arrivedAt == nil))) { timeline in
            let phase = wheel.phase(explanationAt: session.explanationPosition, at: timeline.date, reduceMotion: reduceMotion)
            let arrived = isSettled ? 1 : wheel.arrived(at: timeline.date, reduceMotion: reduceMotion)
            Canvas { context, size in
                if phase.wheelOpacity > 0, phase.open < 1 { draw(phase, arrived: arrived, in: &context, size: size) }
            }
            .opacity(phase.wheelOpacity)
        }
        .ignoresSafeArea()
        .opacity(session.presence(at: wheel.position))
        .opacity(wheel.isVisible ? 1 : 0)
        .animation(.easeInOut(duration: wheel.isVisible ? wheel.fadeInTime : 0.8), value: wheel.isVisible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: wheel.arrivedAt) {
            isSettled = false
            guard wheel.arrivedAt != nil else { return }
            try? await Task.sleep(for: .seconds(0.75))
            if !Task.isCancelled { isSettled = true }
        }
    }

    /// Drawn in the units of the onboarding wheel, whose outer ring has radius 90.
    private func draw(_ phase: WheelPhase, arrived: Double, in context: inout GraphicsContext, size: CGSize) {
        let (center, radius) = phase.place(diameter: diameter, topInset: topInset, in: size)
        let scale = radius / 90
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: scale, y: scale)

        let ink = 1 - ease((phase.open - 0.6) / 0.4) // the last of it clears the page
        // Hairlines vanish at small sizes, so they thicken as the wheel shrinks.
        let weight = 1.5 * pow(78 / radius, 0.7)
        let bright = pow(Self.ringRadius(diameter) / radius, 0.7)
        let rimWidth = 4 * min(max(radius / 60, 0.7), 1) / scale

        let steps = session.verses.count + 1
        let read = session.progress(at: min(wheel.position, Double(session.verses.upperBound)), arrived: arrived)
        let progress = min(read + phase.fill / Double(steps), 1)
        let step = 360 / Double(steps)
        let gap = min(13, step * 0.4)
        let rimStyle = StrokeStyle(lineWidth: rimWidth, lineCap: .round)
        for i in 0..<steps {
            let start = Double(i) * step + gap / 2, sweep = step - gap
            context.stroke(arc(102, from: start, sweep: sweep), with: .color(color.opacity(0.2 * ink)), style: rimStyle)
            let fill = min(max(progress * Double(steps) - Double(i), 0), 1)
            if fill > 0 {
                context.stroke(arc(102, from: start, sweep: sweep * fill), with: .color(color.opacity(ink)), style: rimStyle)
            }
        }

        let turn = progress * 360
        context.rotate(by: .degrees(turn + phase.spin + (phase.pausesInMiddle ? 0 : phase.open * 60)))
        let faint = GraphicsContext.Shading.color(color.opacity(0.4 * ink))
        for (r, width) in [(90.0, 0.5), (75, 0.3), (30, 0.4), (15, 0.3)] {
            context.stroke(circle(0, 0, r), with: faint, lineWidth: width * weight)
        }
        for i in 0..<6 {
            let a = Double(i) * .pi / 3
            context.stroke(circle(cos(a) * 20, sin(a) * 20, 3), with: faint, lineWidth: 0.2 * weight)
        }
        // The spokes let go of the hub as it opens, so they never cross the text.
        let inner = 30 * ease(phase.open / 0.6)
        for i in 0..<8 {
            let a = Double(i) * .pi / 4
            var spoke = Path()
            spoke.move(to: CGPoint(x: cos(a) * inner, y: sin(a) * inner))
            spoke.addLine(to: CGPoint(x: cos(a) * 70, y: sin(a) * 70))
            let bead = circle(cos(a) * 50, sin(a) * 50, 8)
            context.stroke(spoke, with: faint, lineWidth: 0.2 * weight)
            context.stroke(bead, with: faint, lineWidth: 0.3 * weight)
            // How far the wheel turns before this spoke reaches the top. Spoke 6 starts there.
            let lit = min(max((turn - Double((14 - i) % 8) * 45) / 10, 0), 1)
            if lit > 0 {
                let shading = GraphicsContext.Shading.color(color.opacity(0.95 * lit * ink))
                context.stroke(spoke, with: shading, lineWidth: 0.68 * bright)
                context.stroke(bead, with: shading, lineWidth: 1.02 * bright)
            }
        }
    }

    private func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    /// Clockwise from the top.
    private func arc(_ r: CGFloat, from start: Double, sweep: Double) -> Path {
        Path { $0.addArc(center: .zero, radius: r, startAngle: .degrees(start - 90),
                         endAngle: .degrees(start + sweep - 90), clockwise: false) }
    }
}

/// Brings the explanation out of the wheel's center.
struct RevealedByWheel: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let wheel: LessonWheel
    let session: LessonSession

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: !wheel.isOpening)) { timeline in
            let phase = wheel.phase(explanationAt: session.explanationPosition, at: timeline.date, reduceMotion: reduceMotion)
            content
                .scaleEffect(phase.pageScale)
                .opacity(phase.pageOpacity)
        }
    }
}

/// Holds the lesson's last verse back until the closing wheel has shrunk clear of it.
struct UncoveredByWheel: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let wheel: LessonWheel
    /// Nil for every other verse.
    let session: LessonSession?

    func body(content: Content) -> some View {
        content.opacity(session.map {
            wheel.hasOpened ? wheel.phase(explanationAt: $0.explanationPosition, at: .now, reduceMotion: reduceMotion).verseOpacity : 1
        } ?? 1)
    }
}
