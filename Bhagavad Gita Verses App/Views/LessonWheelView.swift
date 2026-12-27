import SwiftUI

/// Where the verse pager is scrolled to, and whether the lesson wheel is showing.
///
/// Kept out of `VerseView`'s own state so that a swipe redraws only the wheel on each frame.
@MainActor
@Observable
final class LessonWheel {
    /// Scroll position in pages; 12.4 is 40% of the way from verse index 12 to 13.
    var position: Double = 0
    private(set) var isVisible = false
    /// When the lesson's first verse arrived, which fills the first step.
    private(set) var arrivedAt: Date?
    /// When the wheel started turning on the explanation; nil while it isn't.
    private(set) var spinningSince: Date?
    /// The angle a spin was stopped at. It unwinds as the reader swipes away.
    private var restingSpin: Double = 0
    @ObservationIgnored private var hasSpun = false
    @ObservationIgnored private var fade: Task<Void, Never>?

    func show() {
        fade?.cancel()
        if !isVisible { isVisible = true }
    }

    /// Shows the wheel, then lets it fade once the reader has had a moment to see it.
    func showBriefly() {
        show()
        fade = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { isVisible = false }
        }
    }

    /// A new lesson: empty until its first verse arrives.
    func reset() {
        hide()
        arrivedAt = nil
        spinningSince = nil
        restingSpin = 0
        hasSpun = false
    }

    func arrive() {
        if arrivedAt == nil { arrivedAt = Date() }
    }

    /// One quick turn the first time the lesson is finished, and a slow one for as long as the
    /// explanation is up.
    func spin() {
        guard spinningSince == nil else { return }
        spinningSince = Date()
    }

    func stopSpinning() {
        guard spinningSince != nil else { return }
        restingSpin = spinAngle(at: Date()).remainder(dividingBy: 360)
        spinningSince = nil
        hasSpun = true
    }

    func spinAngle(at date: Date) -> Double {
        guard let spinningSince else { return restingSpin }
        return restingSpin + Self.spin(after: date.timeIntervalSince(spinningSince), quickTurn: !hasSpun)
    }

    /// Degrees turned: a circle that slows over 1.8 seconds, on top of one every two minutes.
    nonisolated static func spin(after seconds: Double, quickTurn: Bool) -> Double {
        let left = 1 - min(max(seconds / 1.8, 0), 1)
        return 3 * max(seconds, 0) + (quickTurn ? 360 * (1 - left * left * left) : 0)
    }

    func arrived(at date: Date, reduceMotion: Bool) -> Double {
        guard let arrivedAt else { return 0 }
        if reduceMotion { return 1 }
        let t = min(max(date.timeIntervalSince(arrivedAt) / 0.7, 0), 1)
        return t * t * (3 - 2 * t)
    }

    func hide() {
        fade?.cancel()
        isVisible = false
    }

    /// iPhone 16 Pro and taller have room for the larger wheel without moving most verses.
    nonisolated static func diameter(screenHeight: CGFloat) -> CGFloat { screenHeight >= 874 ? 130 : 96 }
    /// From the top safe area to the wheel, and from the wheel to the verse.
    nonisolated static let topPadding: CGFloat = 10
    nonisolated static let gap: CGFloat = 22
}

/// Progress through a lesson: one rim step per verse and one for the explanation, filling as the
/// page turns, while the wheel turns by the same share of a circle and its spokes light as they
/// pass the top. On the explanation it keeps turning.
struct LessonWheelView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let wheel: LessonWheel
    let session: LessonSession
    let diameter: CGFloat
    let color: Color
    /// The first step has finished filling, so nothing moves by itself until the spin.
    @State private var isSettled = false

    var body: some View {
        TimelineView(.animation(paused: wheel.spinningSince == nil && (isSettled || wheel.arrivedAt == nil))) { timeline in
            let progress = session.progress(at: wheel.position,
                                            arrived: isSettled ? 1 : wheel.arrived(at: timeline.date, reduceMotion: reduceMotion))
            let away = min(abs(wheel.position - session.explanationPosition), 1)
            let spin = reduceMotion ? 0 : wheel.spinAngle(at: timeline.date) * (1 - away)
            Canvas { context, size in
                draw(progress, spin: spin, in: &context, size: size)
            }
        }
        .frame(width: diameter, height: diameter)
        .opacity(session.presence(at: wheel.position))
        .opacity(wheel.isVisible ? 1 : 0)
        .animation(.easeInOut(duration: wheel.isVisible ? 0.15 : 0.8), value: wheel.isVisible)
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
    private func draw(_ progress: Double, spin: Double, in context: inout GraphicsContext, size: CGSize) {
        let rim: CGFloat = 102
        let ringRadius = diameter / 2 / 1.17
        let scale = ringRadius / 90
        // Hairlines vanish at small sizes, so they thicken as the wheel shrinks.
        let weight = 1.5 * pow(78 / ringRadius, 0.7)
        let rimWidth = 4 * min(max(ringRadius / 60, 0.7), 1) / scale
        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.scaleBy(x: scale, y: scale)

        let steps = session.verses.count + 1
        let step = 360 / Double(steps)
        let gap = steps > 1 ? min(13, step * 0.4) : 0
        let rimStyle = StrokeStyle(lineWidth: rimWidth, lineCap: .round)
        for i in 0..<steps {
            let start = Double(i) * step + gap / 2, sweep = step - gap
            context.stroke(arc(rim, from: start, sweep: sweep), with: .color(color.opacity(0.2)), style: rimStyle)
            let fill = min(max(progress * Double(steps) - Double(i), 0), 1)
            if fill > 0 {
                context.stroke(arc(rim, from: start, sweep: sweep * fill), with: .color(color), style: rimStyle)
            }
        }

        let turn = progress * 360
        context.rotate(by: .degrees(turn + spin))
        let faint = GraphicsContext.Shading.color(color.opacity(0.4))
        for (radius, width) in [(90.0, 0.5), (75, 0.3), (30, 0.4), (15, 0.3)] {
            context.stroke(circle(0, 0, radius), with: faint, lineWidth: width * weight)
        }
        for i in 0..<6 {
            let a = Double(i) * .pi / 3
            context.stroke(circle(cos(a) * 20, sin(a) * 20, 3), with: faint, lineWidth: 0.2 * weight)
        }
        for i in 0..<8 {
            let a = Double(i) * .pi / 4
            var spoke = Path()
            spoke.move(to: .zero)
            spoke.addLine(to: CGPoint(x: cos(a) * 70, y: sin(a) * 70))
            let bead = circle(cos(a) * 50, sin(a) * 50, 8)
            context.stroke(spoke, with: faint, lineWidth: 0.2 * weight)
            context.stroke(bead, with: faint, lineWidth: 0.3 * weight)
            // How far the wheel turns before this spoke reaches the top. Spoke 6 starts there.
            let lit = min(max((turn - Double((14 - i) % 8) * 45) / 10, 0), 1)
            if lit > 0 {
                let bright = GraphicsContext.Shading.color(color.opacity(0.95 * lit))
                context.stroke(spoke, with: bright, lineWidth: 0.68)
                context.stroke(bead, with: bright, lineWidth: 1.02)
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
