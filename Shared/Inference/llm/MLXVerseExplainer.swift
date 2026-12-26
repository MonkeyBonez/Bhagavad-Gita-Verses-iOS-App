import Foundation

// Compiles only when the MLX-Swift LLM libraries are linked into the target (the app target).
// In the Widgets / App Intent extensions — where MLX is intentionally not linked — this whole
// file drops out and `VerseExplainerFactory` returns the stub instead. Guard the imports so the
// project still builds before the Swift package is added.
#if canImport(MLXLLM)
import MLX
import MLXLLM
import MLXLMCommon

/// On-device explainer backed by MLX-Swift running the 4-bit–quantized Llama-3.2-3B, whose
/// weights are bundled in the app (loaded from a local directory — no network). Selected by
/// `ExplainerTier` for 6 GB-class devices and up. The loaded model is cached in `ModelLoader`;
/// generation streams *cumulative* text. Any load/inference failure degrades to the mapped
/// lesson rather than surfacing an error — the same graceful floor as the stub.
final class MLXVerseExplainer: VerseExplainer, Sendable {
    private let configuration: ModelConfiguration
    private let loader: ModelLoader

    init(configuration: ModelConfiguration, loader: ModelLoader = .shared) {
        self.configuration = configuration
        self.loader = loader
    }

    /// MLX runs on any Metal device (A12+); the tier selector already decided this backend is
    /// appropriate and the weights are bundled, so from the UI's perspective generation is available.
    var availability: ExplainerAvailability { .available }

    func explain(_ context: VerseSceneContext, userSituation: String?) -> AsyncThrowingStream<String, Error> {
        let configuration = self.configuration
        let loader = self.loader
        return AsyncThrowingStream { continuation in
            let task = Task {
                let style = ExplanationPromptStyle.current
                let system = ExplanationPrompt.instructions(for: style)
                let user = ExplanationPrompt.prompt(context, userSituation: userSituation, style: style)
                do {
                    // Keep the Metal buffer cache small — matters on 6 GB devices under pressure.
                    MLX.GPU.set(cacheLimit: 20 * 1024 * 1024)
                    // First use loads ~1.8 GB of bundled weights from flash — a few seconds. The
                    // UI renders the latest snapshot, so this note is replaced once tokens arrive;
                    // without it the load hides behind a bare spinner and reads as a hang.
                    continuation.yield("Reading the verse…")
                    let container = try await loader.container(for: configuration)
                    try await container.perform { (ctx: ModelContext) in
                        let input = try await ctx.processor.prepare(
                            input: UserInput(chat: [.system(system), .user(user)]))
                        // Lesson-first wants a tight paragraph; small models over-write, so cap harder.
                        let params = GenerateParameters(maxTokens: style == .lesson ? 160 : 220,
                                                        temperature: 0.5)
                        let stream = try MLXLMCommon.generate(
                            input: input, parameters: params, context: ctx)
                        var acc = ""
                        for await item in stream {
                            if Task.isCancelled { break }
                            if let chunk = item.chunk {
                                acc += chunk
                                continuation.yield(acc)   // cumulative, like the FM backend
                            }
                        }
                    }
                    continuation.finish()
                } catch {
                    // Graceful floor: show the mapped lesson instead of an error.
                    continuation.yield(context.lesson ?? context.verseText)
                    continuation.finish()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Caches one loaded `ModelContainer` per configuration so the weights aren't reloaded on
/// every explanation. Actor-isolated to serialize concurrent first-loads into a single load.
actor ModelLoader {
    static let shared = ModelLoader()
    private var containers: [String: ModelContainer] = [:]

    func container(for config: ModelConfiguration) async throws -> ModelContainer {
        if let cached = containers[config.name] { return cached }
        let container = try await LLMModelFactory.shared.loadContainer(configuration: config)
        containers[config.name] = container
        return container
    }
}

extension MLXVerseExplainer {
    /// The bundled Llama-3.2-3B weights at `url` (a directory inside the app bundle). Loaded
    /// from disk — no network, no Hub. `ModelConfiguration(directory:)` derives a stable cache
    /// name from the directory, so `ModelLoader`'s per-name cache still works.
    static func bundled(_ url: URL) -> VerseExplainer {
        MLXVerseExplainer(configuration: ModelConfiguration(directory: url))
    }
}
#endif
