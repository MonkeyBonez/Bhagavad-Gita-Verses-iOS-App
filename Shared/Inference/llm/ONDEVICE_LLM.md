# On-device LLM — approach

Goal: generate a short, grounded "why does this verse apply to me?" explanation on-device
(private, offline, free), for the explanation bottom sheet (roadmap #6).

## Current architecture — one bundled model + stub

A **single generative backend**: MLX-Swift running the 4-bit–quantized **Llama-3.2-3B-Instruct**,
whose weights are **bundled in the app**. Devices that can't run it fall back to the stub, which
streams the app's mapped lesson text.

### The tier ladder (`ExplainerTier.recommended`)
Pure and injectable (see `ExplainerTierTests`). Order of decision:
1. **Developer override** (`DefaultsKeys.explainerBackendOverride` = `3b` | `stub`) — lets an
   on-device build A/B a specific backend. Beats the RAM ladder. Obsolete values from earlier
   multi-backend builds (`fm`, `1.5b`/`qwen`) parse as nil and fall through.
2. **MLX Llama-3.2-3B** on 6 GB-class devices (`physicalMemory ≥ 5.3 GB`) — ~2 GB peak RAM;
   fits the ~2.9 GB jetsam budget, aided by the `com.apple.developer.kernel.increased-memory-limit`
   entitlement.
3. **Stub** below that (4 GB-class and under), and as the universal fallback.

`VerseExplainerFactory.make()` maps the tier to a backend, returning the MLX explainer only when
its package is linked (`#if canImport(MLXLLM)`) **and** the weights are present in the bundle
(`BundledExplainerModel.url != nil`) — so callers never hold an explainer whose `explain` would
throw, and the graceful lesson fallback stays reachable.

### Why 4 GB-class devices get the stub
Llama-3.2-3B's ~2 GB peak doesn't fit inside a 4 GB device's jetsam budget — loading it there
gets the process jetsammed (a hard crash), not a catchable error. Rather than ship a second,
weaker small model (Qwen2.5-1.5B was the prior Tier C), the product decision is one model, one
prompt, one QA surface: iPhone XS–13 / SE 3 get the mapped lesson text.

## MLX backend (`MLXVerseExplainer`)
- Package: `mlx-swift-examples` pinned to **2.25.9** (products `MLXLLM` + `MLXLMCommon`), app
  target only — never linked into Widgets / App Intent. Added reproducibly via `add_mlx_package.rb`.
- Loads from a **local directory** via `ModelConfiguration(directory:)` — fully offline, read-only,
  no HuggingFace Hub fetch at runtime. Works in airplane mode from first launch.
- `ModelLoader` (actor) loads the model once and caches the `ModelContainer`; generation streams
  cumulative text. First use loads ~1.8 GB from flash (a few seconds) behind a "Reading the verse…"
  note.
- **Graceful floor:** any load/inference failure (OOM, jetsam, missing weights) degrades to
  streaming the mapped lesson — the same behavior as the stub — instead of surfacing an error.
- Memory hygiene: `MLX.GPU.set(cacheLimit:)` keeps the Metal buffer cache small.

## Bundling the weights (delivery)
The weights ship **inside the app bundle** (no download UI, no onboarding change; offline from
first launch). Consequence: the app download grows ~1.8 GB for all users — including stub-tier
4 GB devices, since folder-reference resources are not app-thinned. Accepted trade-off.

- Weights live under `Shared/Inference/llm/Model/Llama-3.2-3B-Instruct-4bit/` and are added to the
  app target as a **folder reference** (blue folder — copied verbatim to `<App>.app/Llama-3.2-3B-
  Instruct-4bit/`) via `add_bundled_model.rb`.
- They are **not** in git (GitHub's 100 MB/file limit). Only a `README.md` placeholder is tracked,
  so a fresh clone still builds; the runtime required-files check (weights included) makes a placeholder-only folder
  read as "no model" and degrades to the stub.

### Developer setup
Before building for a device, fetch the weights once (from the submodule root):

```sh
./fetch_llm_weights.sh
```

The script curls a **pinned revision** of `mlx-community/Llama-3.2-3B-Instruct-4bit`
(`config.json`, `tokenizer.json`, `tokenizer_config.json`, `model.safetensors`, + tiny extras).
The local-folder tokenizer path hard-requires `tokenizer.json`. If the package pin is ever bumped,
re-verify the required file set.

## History — why Foundation Models and Qwen were removed
Earlier builds were hardware-tiered across four backends. Removed:
- **Apple Foundation Models** (was Tier A on 8 GB / iOS 26 Apple-Intelligence devices, 0 MB): its
  non-disableable guardrails are risky for this app's core inputs (grief, guilt, fear), and having
  a second backend fragments prompt tuning and QA. Owning the model means owning the safety posture.
- **MLX Qwen2.5-1.5B** (was Tier C on 4 GB devices): product call to drop the second model — see
  above. The Mac bake-off (`utils/Scripts/llm_experiments/`) ranked quality Llama-3B > Qwen-1.5B ≫
  Llama-1B; Llama-3B is the one we keep.

## Design (`VerseExplainer.swift`)
- `VerseExplainer` protocol → `explain(context, userSituation) -> AsyncThrowingStream<String>`
  (streams cumulative text for live rendering).
- `VerseSceneContext` + `GitaSceneProvider` = the **context pack**: cast (Arjuna/Krishna/Sanjaya),
  per-chapter theme and scene, the verse, and the app's mapped lesson — fed to the model so the
  explanation is grounded in the actual moment, not generic spirituality.
- `ExplanationPrompt` (pure, unit-tested) builds instructions + prompt; weaves in the user's
  situation when provided. Lesson-first framing is the default (bake-off winner).
- `BundledExplainerModel` locates the bundled weights and gates the factory.

## Verification status
- Pure logic (prompt/context/stub/factory, tier ladder): unit-tested, green
  (`VerseExplainerTests`, `ExplainerTierTests`).
- MLX path: **compiles and links against the real MLXLLM/MLXLMCommon 2.25.9 API.** On-device
  generation is not unit-tested (loads ~1.8 GB; MLX has no Metal device on the simulator, so there
  `loadContainer` throws and `explain` degrades to the lesson). Validated by a sideload test on a
  physical 6 GB device (iPhone 14 Pro / A16).

## On-device test (sideload) — what to measure
The Mac bake-off answered *quality* (Llama-3.2-3B > Qwen-1.5B ≫ 1B). The phone answers what the Mac
can't: does the 3B **fit and run** on a 6 GB device?
- Force each backend via `DefaultsKeys.explainerBackendOverride` (`3b`, then `stub`).
- Real generation should work in **airplane mode** (weights are bundled — no fetch).
- Watch: load time, tokens/sec, peak memory (Instruments / Xcode gauge), and whether the 3B is
  jetsammed under real memory pressure.
