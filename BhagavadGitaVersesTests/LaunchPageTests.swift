import Testing
import Foundation
@testable import Bhagavad_Gita_Verses

/// Who sees onboarding, who sees the page about the 4.0 update, and that each shows only once.
struct LaunchPageTests {
    private func cleanDefaults() -> UserDefaults {
        let name = "LaunchPageTests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func someoneNewSeesOnboardingAndNeverTheUpdatePage() {
        let d = cleanDefaults()
        #expect(OnboardingState.launchPage(defaults: d) == .onboarding)
        OnboardingState.markCompleted(defaults: d)
        #expect(OnboardingState.launchPage(defaults: d) == nil)
    }

    @Test func someoneUpdatingSeesTheUpdatePageOnce() {
        let d = cleanDefaults()
        d.set(true, forKey: DefaultsKeys.onboardingCompleted) // all that 3.2 recorded
        #expect(OnboardingState.launchPage(defaults: d) == .update)
        OnboardingState.markUpdateSeen(defaults: d)
        #expect(OnboardingState.launchPage(defaults: d) == nil)
        #expect(d.object(forKey: DefaultsKeys.onboardingWeek) == nil)
    }
}
