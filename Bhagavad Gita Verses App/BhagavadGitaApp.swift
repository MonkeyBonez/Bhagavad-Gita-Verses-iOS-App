import CoreSpotlight
import SwiftUI
import WidgetKit
import UserNotifications

@main
struct BhagavadGitaApp: App {
    @Environment(\.scenePhase) private var scenePhase
    let quoteModel: QuoteModel
    private let notificationTaps: NotificationTapRouter

    init() {
        // 1) Move data from standard defaults → App Group so widgets can see it on first run
        AppGroupMigration.migrateStandardToAppGroupIfNeeded()
        // 2) Drop lesson-index state left over from an older corpus. Must run AFTER the App
        //    Group migration: import the legacy history first, then invalidate it — the reverse
        //    order would reset an empty store and then import stale indices on top.
        LessonCorpusMigration.resetStaleLessonStateIfNeeded()
        // 3) Ensure legacy weekly pick is migrated BEFORE any consumers compute/read the pick
        WeeklyPickSync.migrateLegacyAnchorIfNeeded()
        let quoteModel = QuoteModel()
        self.quoteModel = quoteModel
        // Must be registered before launch finishes, or the tap that launched the app is lost.
        let notificationTaps = NotificationTapRouter { Self.open($0, in: quoteModel) }
        self.notificationTaps = notificationTaps
        UNUserNotificationCenter.current().delegate = notificationTaps
    }

    var body: some Scene {
        WindowGroup {
            RootContent(quoteModel: quoteModel)
                .onOpenURL { Self.open($0, in: quoteModel) }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    if let url = SpotlightEntry.url(for: activity) { Self.open(url, in: quoteModel) }
                }
                .task(priority: .utility) { await SpotlightEntry.add() }
                .onAppear { handleForegroundTick() }
                .onChange(of: scenePhase) { _, newPhase in
                    // Cover warm foregrounds: .onAppear fires once per view lifetime, so a
                    // resident app crossing into a new week would otherwise never record it.
                    if newPhase == .active { handleForegroundTick() }
                }
        }
    }

    /// Idempotent per-foreground work: record this week's engagement (independent of notification
    /// permission), reconcile the notification queue, and refresh widgets on a new week.
    private func handleForegroundTick() {
        WeeklyEngagement.recordCurrentWeekOpen()
        WeeklyNotificationScheduler.reconcileOnAppOpen()
        refreshWidgetsIfNewWeek()
    }

    /// The single entry point for widgets, the control/App Intent, links, notification taps and Spotlight.
    private static func open(_ url: URL, in quoteModel: QuoteModel) {
        switch DeeplinkCoordinator().handleDeeplink(url) {
        case .none:
            return
        case .quoteOfTheDay:
            quoteModel.setToVerseOfDay()
        case .guidance:
            quoteModel.askForGuidance()
        case .openVerse(let chapter, let verse):
            quoteModel.setToChapterVerse(chapter: chapter, verse: verse)
        }
        WeeklyNotificationScheduler.reconcileOnAppOpen()
    }

    // MARK: - Safety: reload widgets on first app open after midnight
    private func refreshWidgetsIfNewWeek(now: Date = Date()) {
        let anchor = WeeklyPickSync.sundayStart(for: now)
        let key = DefaultsKeys.lastWidgetRefreshAnchorTs
        let lastTs = SharedDefaults.defaults.double(forKey: key)
        let anchorTs = anchor.timeIntervalSince1970
        if lastTs < anchorTs {
            WidgetCenter.shared.reloadAllTimelines()
            SharedDefaults.defaults.set(anchorTs, forKey: key)
        }
    }
}

// MARK: - RootContent with onboarding gate
private struct RootContent: View {
    @State var quoteModel: QuoteModel
    private let launchPage: OnboardingState.LaunchPage?
    @State private var showLaunchPage: Bool
    /// Stays true until the page has slid all the way off, so the verse doesn't animate behind it.
    @State private var isCovered: Bool

    init(quoteModel: QuoteModel) {
        _quoteModel = State(initialValue: quoteModel)
        let page = OnboardingState.launchPage()
        launchPage = page
        _showLaunchPage = State(initialValue: page != nil)
        _isCovered = State(initialValue: page != nil)
    }

    var body: some View {
        VerseView(dailyQuoteModel: quoteModel, isExternalCoverPresented: $isCovered)
            .fullScreenCover(isPresented: $showLaunchPage, onDismiss: {
                isCovered = false
                // Reconcile after onboarding (no-op if notifications weren't enabled)
                WeeklyNotificationScheduler.reconcileOnAppOpen()
            }) {
                if launchPage == .update { UpdatePage() } else { OnboardingView() }
            }
    }
}
