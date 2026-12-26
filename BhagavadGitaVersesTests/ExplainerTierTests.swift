import Testing
import Foundation
@testable import Bhagavad_Gita_Verses

/// The hardware-tiering decision is pure and injectable, so the whole ladder
/// (bundled MLX Llama-3.2-3B → stub) is exercised here without a device.
struct ExplainerTierTests {

    /// A clean, isolated defaults suite per call (no override key set).
    private func cleanDefaults() -> UserDefaults {
        let name = "ExplainerTierTests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private func gb(_ value: Double) -> UInt64 { UInt64(value * 1_073_741_824.0) }

    // MARK: - RAM ladder

    @Test func eightGBDeviceGetsMLX() {
        let t = ExplainerTier.recommended(memoryBytes: gb(7.6), defaults: cleanDefaults())
        #expect(t == .mlx)
    }

    @Test func sixGBDeviceGetsMLX() {
        // A "6 GB" phone reports ~5.6 GB.
        let t = ExplainerTier.recommended(memoryBytes: gb(5.6), defaults: cleanDefaults())
        #expect(t == .mlx)
    }

    /// 4 GB-class devices get the stub by deliberate product decision (no second small model).
    @Test func fourGBDeviceGetsStub() {
        let t = ExplainerTier.recommended(memoryBytes: gb(3.7), defaults: cleanDefaults())
        #expect(t == .stub)
    }

    @Test func threeGBDeviceGetsStub() {
        let t = ExplainerTier.recommended(memoryBytes: gb(2.8), defaults: cleanDefaults())
        #expect(t == .stub)
    }

    // MARK: - Threshold boundary

    // Tested with a clear margin either side of the ~5.3 GB cut, not on the exact float edge — a
    // UInt64 round-trip of `x * giB` lands just under x and would flip a hairline == check. Real
    // devices report ~5.6 / ~3.7, never the exact boundary.
    @Test func aroundThreshold() {
        #expect(ExplainerTier.recommended(memoryBytes: gb(5.4), defaults: cleanDefaults()) == .mlx)
        #expect(ExplainerTier.recommended(memoryBytes: gb(5.2), defaults: cleanDefaults()) == .stub)
    }

    // MARK: - Developer override beats the ladder (for on-device A/B testing)

    @Test func overrideForcesStubOnCapableDevice() {
        let d = cleanDefaults()
        d.set("stub", forKey: DefaultsKeys.explainerBackendOverride)
        let t = ExplainerTier.recommended(memoryBytes: gb(8), defaults: d)
        #expect(t == .stub)
    }

    /// The sideload escape hatch: force MLX on a device the ladder would leave on the stub.
    @Test func overrideForcesMLXBelowThreshold() {
        let d = cleanDefaults()
        d.set("3b", forKey: DefaultsKeys.explainerBackendOverride)
        let t = ExplainerTier.recommended(memoryBytes: gb(3.7), defaults: d)
        #expect(t == .mlx)
    }

    /// Obsolete overrides from earlier multi-backend builds parse as nil, so a stale persisted
    /// value silently falls through to the automatic ladder rather than sticking on a dead tier.
    @Test func staleOverridesFallThroughToLadder() {
        let d1 = cleanDefaults()
        d1.set("fm", forKey: DefaultsKeys.explainerBackendOverride)
        #expect(ExplainerTier.recommended(memoryBytes: gb(5.6), defaults: d1) == .mlx)

        let d2 = cleanDefaults()
        d2.set("1.5b", forKey: DefaultsKeys.explainerBackendOverride)
        #expect(ExplainerTier.recommended(memoryBytes: gb(3.7), defaults: d2) == .stub)
    }

    @Test func unknownOverrideIsIgnored() {
        let d = cleanDefaults()
        d.set("banana", forKey: DefaultsKeys.explainerBackendOverride)
        let t = ExplainerTier.recommended(memoryBytes: gb(5.6), defaults: d)
        #expect(t == .mlx)   // falls through to the RAM ladder
    }

    @Test func overrideAliasesParse() {
        #expect(ExplainerTier.override("3B") == .mlx)
        #expect(ExplainerTier.override("large") == .mlx)
        #expect(ExplainerTier.override("llama") == .mlx)
        #expect(ExplainerTier.override("llama3b") == .mlx)
        #expect(ExplainerTier.override("mlx") == .mlx)
        #expect(ExplainerTier.override("lesson") == .stub)
        #expect(ExplainerTier.override("off") == .stub)
        // Obsolete / unknown values no longer resolve to a tier.
        #expect(ExplainerTier.override("fm") == nil)
        #expect(ExplainerTier.override("qwen") == nil)
        #expect(ExplainerTier.override("1.5b") == nil)
        #expect(ExplainerTier.override("nonsense") == nil)
    }
}
