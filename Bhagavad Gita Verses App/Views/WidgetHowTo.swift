import SwiftUI

/// The first lesson everyone gets, for the drawings.
private let sampleLesson = "Act without attachment to the outcome."

enum WidgetPlace: String, CaseIterable { case home = "Home Screen", lock = "Lock Screen" }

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

/// All the steps on one screen, acted out above in a loop.
struct WidgetHowTo: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State var place: WidgetPlace
    @State private var step = 0

    private var instructions: [(text: String, steps: ClosedRange<Int>)] {
        switch place {
        case .home:
            return [("Go to your Home Screen and hold the Sattvic icon.", 0...1), ("Tap the small widget symbol.", 2...3)]
        case .lock:
            let customize: String
            if #available(iOS 26.0, *) { customize = "Tap Customize." } else { customize = "Tap Customize, then your Lock Screen." }
            return [("Hold your Lock Screen.", 0...0), (customize, 1...1), ("Tap Add Widgets.", 2...2),
                    ("Tap Sattvic, then tap the widget.", 3...3), ("Tap ✕, swipe the list down, then tap Done.", 4...4)]
        }
    }

    var body: some View {
        let paper = Paper(scheme)
        VStack(spacing: 18) {
            Text("Add the widget")
                .font(.custom(Fonts.verseFontName, size: 28))
                .fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 28)
            PlacePicker(place: $place).padding(.horizontal, 40)
            Group {
                if place == .home {
                    // Everything happens at the top, so the phone comes closer and its bottom is cut off.
                    Color.clear
                        .overlay(alignment: .top) { PhonePicture(place: .home, step: step).frame(width: 320, height: 320 * 19.5 / 9).padding(.top, 2) }
                        .clipped()
                } else {
                    PhonePicture(place: .lock, step: step).aspectRatio(9 / 19.5, contentMode: .fit).frame(maxHeight: .infinity)
                }
            }
            .transition(Self.swap)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(instructions.indices, id: \.self) { i in
                    let isNow = instructions[i].steps.contains(step)
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(i + 1)")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(isNow ? paper.page : paper.ink)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(paper.ink.opacity(isNow ? 1 : 0.12)))
                        Text(instructions[i].text)
                            .font(.system(size: 17, weight: .medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .opacity(isNow || step == PhonePicture.finished(place) ? 1 : 0.6)
                    .accessibilityElement(children: .combine)
                }
                if place == .home {
                    Text("The icon turns into the week’s lesson. Tapping it still opens Sattvic.")
                        .font(.system(size: 15))
                        .opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            .id(place)
            .transition(Self.swap)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 32)
            Button("Got it") { dismiss() }
                .buttonStyle(PrimaryButtonStyle(accent: paper.ink, foreground: paper.page, fullWidth: true))
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
        }
        .foregroundStyle(paper.ink)
        .background(paper.background.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .task(id: place) { await play() }
    }

    /// The old steps are gone before the new ones come in, so the two never overlap.
    private static let swap = AnyTransition.asymmetric(insertion: .opacity.animation(.easeIn(duration: 0.2).delay(0.15)),
                                                       removal: .opacity.animation(.easeOut(duration: 0.12)))

    private func play() async {
        step = 0
        while !Task.isCancelled {
            let last = PhonePicture.finished(place)
            let seconds = step == last ? 3.0 : place == .home ? [1.0, 1.4, 1.5, 0.9][step] : 1.9
            guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
            withAnimation(.smooth(duration: 0.45)) { step = step == last ? 0 : step + 1 }
        }
    }
}

// MARK: - The drawing

struct PhonePicture: View {
    @Environment(\.colorScheme) private var scheme
    let place: WidgetPlace
    let step: Int

    static func finished(_ place: WidgetPlace) -> Int { place == .home ? 4 : 5 }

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

    // MARK: Home Screen: 0 rest, 1 hold the icon, 2 the menu, 3 tap the small widget, 4 the widget

    @ViewBuilder
    private func home(_ w: CGFloat, _ h: CGFloat, _ ink: Color) -> some View {
        let isDone = step == 4, isMenu = step == 2 || step == 3
        let slot = cell(row: 2, column: 1, w, h), size = w * 0.185
        Group {
            ForEach(0..<9, id: \.self) { i in
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .stroke(ink.opacity(0.45), lineWidth: 1.5)
                    .frame(width: size, height: size)
                    .position(cell(row: i / 4, column: i % 4, w, h))
            }
            RoundedRectangle(cornerRadius: w * 0.08, style: .continuous)
                .stroke(ink.opacity(0.45), lineWidth: 1.5)
                .frame(width: w * 0.88, height: h * 0.1)
                .position(x: w / 2, y: h * 0.925)
        }
        .opacity(isMenu ? 0.35 : 1)

        // The icon, which grows into the small widget over two rows and two columns.
        let wide = size + w * 0.225
        RoundedRectangle(cornerRadius: isDone ? wide * 0.16 : size * 0.24, style: .continuous)
            .fill(Paper(scheme).widget)
            .overlay {
                RoundedRectangle(cornerRadius: isDone ? wide * 0.16 : size * 0.24, style: .continuous).stroke(ink.opacity(0.75), lineWidth: 1.5)
            }
            .overlay {
                Image("IconNoBackground").resizable().scaledToFit().padding(size * 0.1).opacity(isDone ? 0 : 1)
            }
            .overlay {
                Text(sampleLesson)
                    .font(.custom(Fonts.verseFontName, size: w * 0.052))
                    .foregroundStyle(ink)
                    .multilineTextAlignment(.center)
                    .frame(width: wide * 0.86)
                    .opacity(isDone ? 1 : 0)
            }
            .shadow(color: .black.opacity(isDone || isMenu ? 0.18 : 0), radius: 8, y: 3)
            .frame(width: isDone ? wide : size, height: isDone ? wide : size)
            .scaleEffect(step == 1 ? 0.88 : isMenu ? 1.1 : 1)
            .position(x: slot.x + (isDone ? (wide - size) / 2 : 0), y: slot.y + (isDone ? (wide - size) / 2 : 0))

        // The menu that opens over the icon: icon, small, medium, large.
        VStack(alignment: .leading, spacing: h * 0.012) {
            ForEach(0..<2, id: \.self) { i in
                Capsule().fill(ink.opacity(0.25)).frame(width: w * (i == 0 ? 0.28 : 0.38), height: h * 0.011)
            }
            HStack(spacing: w * 0.035) {
                symbol("square.grid.2x2.fill", w, ink, isOn: false)
                symbol("widget.small", w, ink, isOn: true)
                symbol("widget.medium", w, ink, isOn: false).opacity(0.35)
                symbol("widget.large", w, ink, isOn: false).opacity(0.35)
            }
        }
        .padding(w * 0.045)
        .background(RoundedRectangle(cornerRadius: w * 0.07, style: .continuous).fill(Paper(scheme).widget).shadow(color: .black.opacity(0.2), radius: 10, y: 4))
        .overlay(RoundedRectangle(cornerRadius: w * 0.07, style: .continuous).stroke(ink.opacity(0.5), lineWidth: 1.5))
        .scaleEffect(isMenu ? 1 : 0.4, anchor: .bottom)
        .opacity(isMenu ? 1 : 0)
        .position(menuCenter(w, h))
    }

    private func symbol(_ name: String, _ w: CGFloat, _ ink: Color, isOn: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: w * 0.06))
            .foregroundStyle(ink)
            .frame(width: w * 0.105, height: w * 0.105)
            .background(RoundedRectangle(cornerRadius: w * 0.025).fill(ink.opacity(isOn ? 0.16 : 0)))
    }

    private func cell(row: Int, column: Int, _ w: CGFloat, _ h: CGFloat) -> CGPoint {
        CGPoint(x: w * (0.1625 + 0.225 * Double(column)), y: h * 0.145 + w * 0.225 * Double(row))
    }

    private func menuCenter(_ w: CGFloat, _ h: CGFloat) -> CGPoint {
        let icon = cell(row: 2, column: 1, w, h)
        return CGPoint(x: w * 0.45, y: icon.y - w * 0.27)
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
                .position(x: w / 2, y: h * 0.305)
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

    private func pill(_ text: String, _ w: CGFloat, _ ink: Color) -> some View {
        Text(text)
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
        let isHolding = place == .home ? step == 1 : step == 0
        ZStack {
            Circle().fill(accent.opacity(0.35)).frame(width: w * 0.13)
            Circle().stroke(accent, lineWidth: 2.5).frame(width: w * (isHolding ? 0.27 : 0.13)).opacity(isHolding ? 1 : 0.7)
        }
        .position(spot ?? CGPoint(x: w * 0.6, y: h * 0.7))
        .opacity(spot == nil ? 0 : 1)
    }

    private func fingerSpot(_ w: CGFloat, _ h: CGFloat) -> CGPoint? {
        switch (place, step) {
        case (.home, 1): return cell(row: 2, column: 1, w, h)
        case (.home, 3): return CGPoint(x: menuCenter(w, h).x - w * 0.07, y: menuCenter(w, h).y + h * 0.022)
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
    WidgetHowTo(place: .home)
}
