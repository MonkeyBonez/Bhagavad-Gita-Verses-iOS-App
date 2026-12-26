import SwiftUI

struct JournalSheetView: View {
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isEditorFocused: Bool

    @Binding var query: String

    let isSearching: Bool

    let onSearch: () -> Void
    let onClose: () -> Void

    // Bookmarked theming removed

    private var background: some View {
        colorScheme == .light ? AppColors.parchment.linearGradient : AppColors.peacockBackground
    }

    private var foregroundColor: Color { colorScheme == .light ? AppColors.lightPeacock : AppColors.parchment }
    
    private var placeholderColor: Color { colorScheme == .light ? AppColors.lightPeacock : AppColors.lavender }
    
    private var fontSize: CGFloat {
        16
    }

    var body: some View {
            NavigationView {
                ZStack {
                    background
                        .ignoresSafeArea()
                    VStack(alignment: .leading, spacing: 12) {
                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $query)
                                .scrollContentBackground(.hidden)
                                .font(.system(size: fontSize))
                                .foregroundStyle(foregroundColor)
                                .padding(.horizontal, 10)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .focused($isEditorFocused)
                            if query.isEmpty {
                                Text("What do you need help navigating?")
                                    .font(.system(size: fontSize))
                                    .foregroundStyle(placeholderColor.opacity(0.5))
                                    .padding(.top, 8)
                                    .padding(.leading, 16)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                    .padding()
                    .task {
                        // Focus the editor when the sheet appears
                        isEditorFocused = true
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(action: { onClose() }) {
                                Image(systemName: "xmark")
                            }
                            .tint(foregroundColor)
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            if #available(iOS 26.0, *) {
                                Button(action: { onSearch(); onClose() }) {
                                    Image(systemName: "sparkle.magnifyingglass")
                                }
                                .buttonStyle(.glassProminent)
                                .tint(AppColors.vividPurple)
                                .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            } else {
                                Button(action: { onSearch(); onClose() }) {
                                    Image(systemName: "sparkle.magnifyingglass")
                                }
                                .tint(foregroundColor)
                                .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                    }
                }
            }
//        .background(background.ignoresSafeArea())
    }
}

// MARK: - Preview
#Preview("Guidance Sheet") {
    struct Wrapper: View {
        @State var query: String = ""

        var body: some View {
            JournalSheetView(
                query: $query,
                isSearching: false,
                onSearch: {},
                onClose: {}
            )
        }
    }
    return Wrapper()
}



