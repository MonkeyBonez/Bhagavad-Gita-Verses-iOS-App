import AppIntents
import SwiftUI

struct OpenGuidanceIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Guidance"
    static let description = IntentDescription("Pick how you feel and receive guidance from the Bhagavad Gita.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        EnvironmentValues().openURL(DeeplinkScheme.createDeeplink(path: .guidance))
        return .result()
    }
}

/// What Siri, Shortcuts and iPhone search offer without any setup.
struct SattvicShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenVerseOfDayIntent(),
                    phrases: ["Open this week's lesson in \(.applicationName)",
                              "Open the weekly verse in \(.applicationName)",
                              "Open my \(.applicationName) lesson"],
                    shortTitle: "This Week's Lesson", systemImageName: "book")
        AppShortcut(intent: OpenGuidanceIntent(),
                    phrases: ["Get guidance from \(.applicationName)",
                              "Ask \(.applicationName) for guidance"],
                    shortTitle: "Get Guidance", systemImageName: "sparkles")
    }
}
