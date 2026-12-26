import Foundation

/// Chooses the on-device explanation backend from the device's hardware capability.
///
/// The app ships a single generative backend — MLX Llama-3.2-3B (4-bit), whose weights are
/// bundled in the app (see `ONDEVICE_LLM.md`). It needs a 6 GB-class device to fit within the
/// jetsam budget (~2 GB peak RAM, aided by the `increased-memory-limit` entitlement); below
/// that, and as the universal fallback, the stub streams the mapped lesson text.
///
/// 4 GB-class devices (iPhone XS–13 / SE 3) intentionally get the stub — a deliberate product
/// call to keep one model, one prompt, and one QA surface rather than a second small model.
///
/// `ProcessInfo.physicalMemory` reports a little under the marketing figure (a "6 GB" phone
/// reports ~5.6 GB), so the threshold sits below the round number. Pure and injectable so the
/// tiering can be unit-tested without a device.
enum ExplainerTier: String, Equatable {
    case mlx      // Llama-3.2-3B — bundled, 6 GB-class and up
    case stub     // lesson text only

    /// Bytes-per-GiB, so the threshold reads in GB.
    private static let giB = 1_073_741_824.0

    /// Parse a developer override string (App Group defaults) into a tier. Obsolete values from
    /// earlier multi-backend builds ("fm", "1.5b"/"qwen") return nil, so a stale persisted
    /// override silently falls through to the automatic ladder — no migration needed.
    static func override(_ raw: String) -> ExplainerTier? {
        switch raw.lowercased() {
        case "3b", "large", "mlx", "mlxlarge", "llama", "llama3b": return .mlx
        case "stub", "off", "lesson", "none": return .stub
        default: return nil
        }
    }

    /// The backend this device should use. Honors a developer override first, then falls back to
    /// a RAM-tiered choice: the bundled MLX model on 6 GB-class devices, the stub below that.
    static func recommended(
        memoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        defaults: UserDefaults = SharedDefaults.defaults
    ) -> ExplainerTier {
        if let raw = defaults.string(forKey: DefaultsKeys.explainerBackendOverride),
           let forced = override(raw) {
            return forced
        }

        let gb = Double(memoryBytes) / giB
        if gb >= 5.3 { return .mlx }   // 6 GB-class (reports ~5.6)
        return .stub
    }
}
