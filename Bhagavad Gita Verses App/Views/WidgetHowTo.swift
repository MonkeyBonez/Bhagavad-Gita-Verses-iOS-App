import SwiftUI

/// The first lesson everyone gets, for the drawings.
private let sampleLesson = "Act without attachment to the outcome."
/// The start of its verse, which is what the wide widget shows.
private let sampleVerse = "Your right is only to work, but not to its results…"

enum WidgetPlace: String, CaseIterable { case lock = "Lock Screen", home = "Home Screen" }

/// The app's onboarding colors.
struct Paper {
    let isLight: Bool
    init(_ scheme: ColorScheme) { isLight = scheme == .light }
    var ink: Color { isLight ? AppColors.lightPeacock : AppColors.parchment }
    var page: Color { isLight ? AppColors.parchment : AppColors.greenPeacock }
    var background: LinearGradient { isLight ? AppColors.parchment.linearGradient : AppColors.peacockBackground }
    /// What the real widget is painted with.
    var widget: LinearGradient { isLight ? AppColors.parchmentSolidAsGradient : AppColors.peacockBackground }
}

struct PlacePicker: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var place: WidgetPlace

    var body: some View {
        let paper = Paper(scheme)
        HStack(spacing: 4) {
            ForEach(WidgetPlace.allCases, id: \.self) { option in
                Button { withAnimation(.smooth(duration: 0.3)) { place = option } } label: {
                    Text(option.rawValue)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(option == place ? paper.page : paper.ink)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(paper.ink.opacity(option == place ? 1 : 0)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == place ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(paper.ink.opacity(0.08)))
        .sensoryFeedback(.selection, trigger: place)
    }
}

// MARK: - How to add it

/// The steps, acted out one at a time. They play by themselves, and Next or a dot moves on sooner.
/// It ends on the finished widget.
struct WidgetHowTo: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State var place = WidgetPlace.lock
    /// Off where the reader has already chosen, so that there is only ever one switch.
    var hasPicker = true
    @State private var frame = 0
    @State private var finishedAt = Date.distantPast
    /// Changes whenever the reader moves, so that the wait for the next frame starts over.
    @State private var moves = 0

    private var instructions: [(text: String, frames: ClosedRange<Int>)] {
        switch place {
        case .home:
            let edit: String, done: String
            if #available(iOS 27.0, *) {
                (edit, done) = ("Tap the paintbrush, then Add Widget.", "Tap the checkmark.")
            } else {
                (edit, done) = ("Tap Edit, then Add Widget.", "Tap Done.")
            }
            return [("Swipe up to leave Sattvic.", 0...1), ("Hold an empty spot on your Home Screen.", 2...2), (edit, 3...4),
                    ("Find Sattvic, choose a widget and tap Add Widget.", 5...5), (done, 6...6)]
        case .lock:
            let customize: String
            if #available(iOS 26.0, *) { customize = "Tap Customize." } else { customize = "Tap Customize, then your Lock Screen." }
            return [("Hold your Lock Screen.", 0...0), (customize, 1...1), ("Tap Add Widgets.", 2...2),
                    ("Tap Sattvic, then tap the widget.", 3...3), ("Tap ✕, swipe the list down, then tap Done.", 4...4)]
        }
    }

    /// The step being shown, or the number of steps once they are done.
    private var current: Int { instructions.firstIndex { $0.frames.contains(frame) } ?? instructions.count }

    private var caption: String {
        if !isFinished { return instructions[current].text }
        return place == .home ? "Now it’s on your Home Screen." : "Now it’s on your Lock Screen."
    }

    private var isFinished: Bool { frame == PhonePicture.finished(place) }

    var body: some View {
        let paper = Paper(scheme)
        VStack(spacing: 14) {
            Text(hasPicker ? "Add the widget" : "Add to your \(place.rawValue)")
                .font(.custom(Fonts.verseFontName, size: 28))
                .fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 28)
            if hasPicker { PlacePicker(place: $place).padding(.horizontal, 40) }
            Text(caption)
                .font(.system(size: 19, weight: .semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300, minHeight: 50)
                .id(caption)
                .transition(Self.swap)
            PhonePicture(place: place, step: frame)
                .aspectRatio(9 / 19.5, contentMode: .fit)
                .frame(maxHeight: .infinity)
                .id(place)
                .transition(Self.swap)
                .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(instructions.indices, id: \.self) { i in
                    Button { move(to: instructions[i].frames.lowerBound) } label: {
                        Capsule()
                            .fill(paper.ink.opacity(i <= current ? 1 : 0.25))
                            .frame(width: i == current ? 22 : 8, height: 8)
                            .frame(minWidth: 32, minHeight: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(i + 1): \(instructions[i].text)")
                }
            }
            Button(isFinished ? "Got it" : "Next", action: next)
                .buttonStyle(PrimaryButtonStyle(accent: paper.ink, foreground: paper.page, fullWidth: true))
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
        }
        .foregroundStyle(paper.ink)
        .background(paper.background.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .onChange(of: place) { frame = 0; moves += 1 }
        .task(id: moves) { await play() }
    }

    /// The old steps are gone before the new ones come in, so the two never overlap.
    private static let swap = AnyTransition.asymmetric(insertion: .opacity.animation(.easeIn(duration: 0.2).delay(0.15)),
                                                       removal: .opacity.animation(.easeOut(duration: 0.12)))

    private func next() {
        if isFinished {
            // It may have finished by itself just as the finger came down for Next.
            if Date().timeIntervalSince(finishedAt) > 0.7 { dismiss() }
        } else {
            let following = instructions.first { $0.frames.lowerBound > frame }?.frames.lowerBound
            move(to: following ?? PhonePicture.finished(place))
        }
    }

    private func move(to new: Int) {
        show(new)
        finishedAt = .distantPast // they asked for it, so the button can close at once
        moves += 1
    }

    private func show(_ new: Int) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { frame = new }
    }

    private func play() async {
        while !isFinished {
            // The swipe and the tap on the first button lead straight into what they open.
            let isBrief = place == .home && [0, 1, 3].contains(frame)
            guard (try? await Task.sleep(for: .seconds(isBrief ? 1.3 : 2.4))) != nil else { return }
            // Without motion, a step still shows what it leads to, but moving on is up to the reader.
            if reduceMotion, !instructions.contains(where: { $0.frames.contains(frame) && $0.frames.contains(frame + 1) }) { return }
            show(frame + 1)
            if isFinished { finishedAt = Date() }
        }
    }
}

// MARK: - The drawing

struct PhonePicture: View {
    @Environment(\.colorScheme) private var scheme
    let place: WidgetPlace
    let step: Int
    /// Only the finished widget, seen from close by, so the Lock Screen one sits under the clock.
    var isShowcase = false

    static func finished(_ place: WidgetPlace) -> Int { place == .home ? 7 : 5 }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, ink = Paper(scheme).ink
            ZStack {
                if place == .home { home(w, h, ink) } else { lock(w, h, ink) }
                RoundedRectangle(cornerRadius: w * 0.15, style: .continuous).stroke(ink.opacity(0.75), lineWidth: 2)
                Capsule().stroke(ink.opacity(0.75), lineWidth: 2)
                    .frame(width: w * 0.28, height: h * 0.032)
                    .position(x: w / 2, y: h * 0.042)
                finger(w, h, ink)
            }
            .clipShape(RoundedRectangle(cornerRadius: w * 0.15, style: .continuous).inset(by: -2))
        }
    }

    // MARK: Home Screen: 0 Sattvic open, 1 leaving it, 2 hold, 3 Edit, 4 Add Widget, 5 the gallery, 6 Done, 7 the widget

    @ViewBuilder
    private func home(_ w: CGFloat, _ h: CGFloat, _ ink: Color) -> some View {
        let hasWidget = step >= 6, isEditing = (3...6).contains(step)
        let size = w * 0.185, wide = CGSize(width: w * 0.86, height: w * 0.41)
        Group {
            ForEach(0..<16, id: \.self) { i in
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .stroke(ink.opacity(0.45), lineWidth: 1.5)
                    .overlay(alignment: .topLeading) { badge(size * 0.34, ink).offset(x: -size * 0.1, y: -size * 0.1).opacity(isEditing ? 1 : 0) }
                    .frame(width: size, height: size)
                    .position(cell(row: i / 4 + (hasWidget ? 2 : 0), column: i % 4, w, h))
            }
            RoundedRectangle(cornerRadius: w * 0.08, style: .continuous)
                .stroke(ink.opacity(0.45), lineWidth: 1.5)
                .frame(width: w * 0.88, height: h * 0.1)
                .position(x: w / 2, y: h * 0.925)
        }
        .opacity(step == 4 ? 0.35 : 1)

        // The widget, across the top two rows.
        wideWidget(wide, w, ink)
            .overlay(alignment: .topLeading) { badge(size * 0.34, ink).offset(x: -size * 0.1, y: -size * 0.1).opacity(isEditing ? 1 : 0) }
            .scaleEffect(hasWidget ? 1 : 0.8)
            .opacity(hasWidget ? 1 : 0)
            .position(x: w / 2, y: cell(row: 0, column: 0, w, h).y + w * 0.1125)

        homeButtons(w, h, ink, isEditing: isEditing)

        // The gallery, from the bottom.
        VStack(spacing: h * 0.03) {
            HStack(spacing: w * 0.03) {
                Image("IconNoBackground").resizable().scaledToFit().frame(height: w * 0.12)
                Text("Sattvic").font(.system(size: w * 0.06, weight: .semibold))
                Spacer()
            }
            Text("Verse of the Week").font(.system(size: w * 0.075, weight: .bold)).padding(.top, h * 0.03)
            wideWidget(CGSize(width: w * 0.8, height: w * 0.38), w, ink).padding(.top, h * 0.02)
            Spacer(minLength: 0)
            HStack(spacing: w * 0.025) { ForEach([0.3, 1], id: \.self) { Circle().fill(ink.opacity($0)).frame(width: w * 0.025) } }
            pill("Add Widget", w, ink).scaleEffect(1.15)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, w * 0.07)
        .padding(.top, h * 0.03)
        .padding(.bottom, h * 0.055)
        .frame(width: w, height: h * 0.88)
        .background(UnevenRoundedRectangle(topLeadingRadius: w * 0.1, topTrailingRadius: w * 0.1, style: .continuous).fill(Paper(scheme).page))
        .overlay(UnevenRoundedRectangle(topLeadingRadius: w * 0.1, topTrailingRadius: w * 0.1, style: .continuous).stroke(ink.opacity(0.4), lineWidth: 1.5))
        .position(x: w / 2, y: h * (step == 5 ? 0.56 : 1.5))

        // Sattvic itself, open until it is swiped away.
        VStack(spacing: h * 0.03) {
            Image("IconNoBackground").resizable().scaledToFit().frame(height: w * 0.26)
            Text(sampleLesson)
                .font(.custom(Fonts.verseFontName, size: w * 0.085))
                .multilineTextAlignment(.center)
            Capsule().fill(ink.opacity(0.6)).frame(width: w * 0.36, height: 3).frame(maxHeight: .infinity, alignment: .bottom)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, w * 0.12)
        .padding(.top, h * 0.24)
        .padding(.bottom, h * 0.02)
        .frame(width: w, height: h)
        .background(RoundedRectangle(cornerRadius: w * 0.15, style: .continuous).fill(Paper(scheme).page))
        .overlay(RoundedRectangle(cornerRadius: w * 0.15, style: .continuous).stroke(ink.opacity(0.75), lineWidth: 2))
        .scaleEffect(step == 0 ? 1 : 0.35)
        .opacity(step == 0 ? 1 : 0)
        .position(x: w / 2, y: h * (step == 0 ? 0.5 : 0.4))
    }

    /// The buttons that holding the Home Screen brings up, and the menu the first one opens.
    @ViewBuilder
    private func homeButtons(_ w: CGFloat, _ h: CGFloat, _ ink: Color, isEditing: Bool) -> some View {
        Group {
            if #available(iOS 27.0, *) {
                pill(Image(systemName: "paintbrush.pointed.fill"), w, ink).position(x: w * 0.19, y: h * 0.043)
                pill(Image(systemName: "checkmark"), w, ink).position(x: w * 0.81, y: h * 0.043)
            } else {
                pill("Edit", w, ink).position(x: w * 0.19, y: h * 0.043)
                pill("Done", w, ink).position(x: w * 0.81, y: h * 0.043)
            }
        }
        .opacity(isEditing && step != 5 ? 1 : 0)
        VStack(alignment: .leading, spacing: h * 0.022) {
            Label("Add Widget", systemImage: "widget.small.badge.plus").font(.system(size: w * 0.06, weight: .semibold))
            ForEach([0.3, 0.38, 0.26], id: \.self) { Capsule().fill(ink.opacity(0.2)).frame(width: w * $0, height: h * 0.011) }
        }
        .foregroundStyle(ink)
        .padding(w * 0.06)
        .background(RoundedRectangle(cornerRadius: w * 0.08, style: .continuous).fill(Paper(scheme).page).shadow(color: .black.opacity(0.2), radius: 10, y: 4))
        .overlay(RoundedRectangle(cornerRadius: w * 0.08, style: .continuous).stroke(ink.opacity(0.5), lineWidth: 1.5))
        .scaleEffect(step == 4 ? 1 : 0.3, anchor: .topLeading)
        .opacity(step == 4 ? 1 : 0)
        .position(x: w * 0.36, y: h * 0.165)
    }

    private func wideWidget(_ size: CGSize, _ w: CGFloat, _ ink: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: w * 0.075, style: .continuous)
        return Text(sampleVerse)
            .font(.custom(Fonts.verseFontName, size: size.width * 0.078))
            .foregroundStyle(ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, w * 0.06)
            .frame(width: size.width, height: size.height)
            .background(shape.fill(Paper(scheme).widget).shadow(color: .black.opacity(0.16), radius: 8, y: 3))
            .overlay(shape.stroke(ink.opacity(0.75), lineWidth: 1.5))
    }

    private func badge(_ size: CGFloat, _ ink: Color) -> some View {
        Circle().fill(ink)
            .overlay(Capsule().fill(Paper(scheme).page).frame(width: size * 0.5, height: max(1, size * 0.14)))
            .frame(width: size, height: size)
    }

    private func cell(row: Int, column: Int, _ w: CGFloat, _ h: CGFloat) -> CGPoint {
        CGPoint(x: w * (0.1625 + 0.225 * Double(column)), y: h * 0.145 + w * 0.225 * Double(row))
    }

    // MARK: Lock Screen: 0 hold, 1 Customize, 2 Add Widgets, 3 the list, 4 Done, 5 the widget

    @ViewBuilder
    private func lock(_ w: CGFloat, _ h: CGFloat, _ ink: Color) -> some View {
        let hasWidget = step >= 4
        ZStack {
            RoundedRectangle(cornerRadius: w * 0.13, style: .continuous).stroke(ink.opacity(step == 1 ? 0.6 : 0), lineWidth: 2)
            Text("Monday, January 4")
                .font(.system(size: w * 0.055, weight: .semibold))
                .position(x: w / 2, y: h * 0.115)
            Text("9:41")
                .font(.system(size: w * 0.27, weight: .light))
                .position(x: w / 2, y: h * 0.195)
            RoundedRectangle(cornerRadius: w * 0.04, style: .continuous)
                .stroke(ink.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, dash: step == 2 ? [5, 4] : []))
                .overlay { Label("Add Widgets", systemImage: "plus").font(.system(size: w * 0.05, weight: .medium)).opacity(step == 2 ? 1 : 0) }
                .frame(width: w * 0.8, height: h * 0.085)
                .position(x: w / 2, y: h * (step == 3 ? 0.305 : Self.addWidgetsY))
                .opacity((2...4).contains(step) ? 1 : 0)
            Text("Act without attachment\nto the outcome.")
                .font(.custom(Fonts.verseFontName, size: w * 0.062))
                .multilineTextAlignment(.center)
                .position(x: w / 2, y: h * (isShowcase ? 0.305 : Self.addWidgetsY))
                .opacity(hasWidget ? 1 : 0)
            ForEach([0.18, 0.82], id: \.self) { x in
                Circle().stroke(ink.opacity(0.5), lineWidth: 1.5).frame(width: w * 0.15).position(x: w * x, y: h * 0.9)
            }
        }
        .foregroundStyle(ink)
        .scaleEffect(step == 1 ? 0.72 : 1)

        pill("Customize", w, ink).position(x: w / 2, y: h * 0.915).opacity(step == 1 ? 1 : 0)
        pill("Done", w, ink).position(x: w * 0.8, y: h * 0.048).opacity(step == 4 ? 1 : 0)

        // The list of widgets, from the bottom.
        VStack(spacing: h * 0.018) {
            HStack(spacing: w * 0.03) {
                Image("IconNoBackground").resizable().scaledToFit().frame(width: w * 0.12, height: w * 0.12)
                Text("Sattvic").font(.system(size: w * 0.06, weight: .semibold))
                Spacer()
            }
            Text("Act without attachment\nto the outcome.")
                .font(.custom(Fonts.verseFontName, size: w * 0.062))
                .multilineTextAlignment(.center)
                .frame(width: w * 0.66, height: h * 0.09)
                .background(RoundedRectangle(cornerRadius: w * 0.04).fill(ink.opacity(0.1)))
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink)
        .padding(w * 0.07)
        .frame(width: w, height: h * 0.42)
        .background(Paper(scheme).widget)
        .overlay(alignment: .top) { Rectangle().fill(ink.opacity(0.4)).frame(height: 1.5) }
        .position(x: w / 2, y: h * (step == 3 ? 0.79 : 1.25))
    }

    /// Since iOS 26 the button starts near the bottom, and the widget lands under the clock.
    private static var addWidgetsY: CGFloat {
        if #available(iOS 26.0, *) { 0.77 } else { 0.305 }
    }

    private func pill(_ text: String, _ w: CGFloat, _ ink: Color) -> some View { pill(Text(text), w, ink) }

    private func pill(_ content: some View, _ w: CGFloat, _ ink: Color) -> some View {
        content
            .font(.system(size: w * 0.055, weight: .semibold))
            .foregroundStyle(Paper(scheme).page)
            .padding(.horizontal, w * 0.05)
            .padding(.vertical, w * 0.025)
            .background(Capsule().fill(ink))
    }

    // MARK: The finger

    @ViewBuilder
    private func finger(_ w: CGFloat, _ h: CGFloat, _ ink: Color) -> some View {
        let accent = scheme == .light ? AppColors.vividPurple : AppColors.lavender
        let spot = fingerSpot(w, h)
        // Holding is a wide ring that fills; tapping is a small dot.
        let isHolding = step == (place == .home ? 2 : 0)
        ZStack {
            Circle().fill(accent.opacity(0.35)).frame(width: w * 0.13)
            Circle().stroke(accent, lineWidth: 2.5).frame(width: w * (isHolding ? 0.27 : 0.13)).opacity(isHolding ? 1 : 0.7)
        }
        .position(spot ?? CGPoint(x: w / 2, y: h * 0.7))
        .opacity(spot == nil ? 0 : 1)
    }

    private func fingerSpot(_ w: CGFloat, _ h: CGFloat) -> CGPoint? {
        switch (place, step) {
        case (.home, 0): return CGPoint(x: w / 2, y: h * 0.96)
        case (.home, 1): return CGPoint(x: w / 2, y: h * 0.55)
        case (.home, 2): return CGPoint(x: w / 2, y: h * 0.72)
        case (.home, 3): return CGPoint(x: w * 0.19, y: h * 0.043)
        case (.home, 4): return CGPoint(x: w * 0.3, y: h * 0.122)
        case (.home, 5): return CGPoint(x: w / 2, y: h * 0.93)
        case (.home, 6): return CGPoint(x: w * 0.81, y: h * 0.043)
        case (.lock, 0): return CGPoint(x: w / 2, y: h * 0.6)
        case (.lock, 1): return CGPoint(x: w / 2, y: h * 0.915)
        case (.lock, 2): return CGPoint(x: w / 2, y: h * Self.addWidgetsY)
        case (.lock, 3): return CGPoint(x: w / 2, y: h * 0.735)
        case (.lock, 4): return CGPoint(x: w * 0.8, y: h * 0.048)
        default: return nil
        }
    }
}

// MARK: - The offer

/// Offers the widget at the end of a weekly lesson. `Nudge` decides when.
struct WidgetOffer: View {
    @Environment(\.colorScheme) private var scheme
    var lesson: String?
    let onShow: () -> Void
    let onClose: () -> Void

    var body: some View {
        let paper = Paper(scheme)
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Text(lesson ?? sampleLesson)
                    .font(.custom(Fonts.verseFontName, size: 11))
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                    .padding(6)
                    .frame(width: 78, height: 78)
                    .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(paper.widget))
                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(paper.ink.opacity(0.4), lineWidth: 1))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Keep this lesson in sight")
                        .font(.custom(Fonts.verseFontName, size: 21)).fontWeight(.semibold)
                    Text("Put each week’s lesson on your Home Screen or Lock Screen.")
                        .font(.custom(Fonts.supportingFontName, size: 15)).opacity(0.8)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button("Not now", action: onClose)
                    .buttonStyle(SecondaryButtonStyle(foreground: paper.ink))
                Button("Show me how", action: onShow)
                    .buttonStyle(PrimaryButtonStyle(accent: paper.ink, foreground: paper.page, fullWidth: true))
            }
        }
        .foregroundStyle(paper.ink)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(paper.page).shadow(color: .black.opacity(0.2), radius: 18, y: 6))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }
}

#Preview {
    WidgetHowTo()
}
