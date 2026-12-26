# Llama-3.2-3B-Instruct-4bit (MLX weights)

The model weights are **not** committed to git (the `model.safetensors` file is ~1.8 GB,
far over GitHub's 100 MB/file limit). Only this README is tracked, so the folder exists on
a fresh clone and the Xcode folder-reference copy phase never fails.

**Before building for a device, run** (from the submodule root):

```sh
./fetch_llm_weights.sh
```

That downloads the pinned MLX 4-bit weights into this directory. Until then the app builds
fine but degrades to the stub explainer (mapped lesson text) at runtime — see
`../../ONDEVICE_LLM.md`.
