import SwiftUI

/// The last page of onboarding: what the widget is for, a button that shows how, and a way past it.
struct WidgetsPage: View {
    @Environment(\.colorScheme) private var scheme
    let onDone: () -> Void
    @State private var place = WidgetPlace.lock
    @State private var showsHow = false
    /// The places whose steps have been watched.
    @State private var seen: Set<WidgetPlace> = []

    var body: some View {
        let paper = Paper(scheme), hasSeenHow = seen.contains(place)
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                Text("Wisdom at a glance")
                    .font(.custom(Fonts.verseFontName, size: 32))
                    .fontWeight(.semibold)
                Text("Keep the week’s verse or lesson where you’ll see it, as a quiet reminder through the day.")
                    .font(.custom(Fonts.supportingFontName, size: 18))
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 30)
                PlacePicker(place: $place).padding(.horizontal, 40)
            }
            .multilineTextAlignment(.center)
            // The top of a phone, cut off by the buttons.
            Color.clear
                .overlay(alignment: .top) {
                    PhonePicture(place: place, step: PhonePicture.finished(place), isShowcase: true)
                        .frame(width: 290, height: 290 * 19.5 / 9)
                        .padding(.top, 20)
                        .id(place)
                        .transition(.opacity)
                }
                .clipped()
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Button(hasSeenHow ? "Done" : "Show me how") { if hasSeenHow { onDone() } else { showsHow = true } }
                    .buttonStyle(PrimaryButtonStyle(accent: paper.ink, foreground: paper.page, fullWidth: true))
                Button(hasSeenHow ? "Show me again" : seen.isEmpty ? "Maybe later" : "Done") { if hasSeenHow { showsHow = true } else { onDone() } }
                    .font(.system(size: 17, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .foregroundStyle(paper.ink)
        .sheet(isPresented: $showsHow, onDismiss: { seen.insert(place) }) { WidgetHowTo(place: place, hasPicker: false) }
    }
}

#Preview {
    WidgetsPage {}
}
