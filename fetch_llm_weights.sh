#!/usr/bin/env bash
#
# Downloads the bundled on-device LLM weights (MLX 4-bit Llama-3.2-3B-Instruct) into
# Shared/Inference/llm/Model/Llama-3.2-3B-Instruct-4bit/, where the Xcode app target
# copies them into the app bundle via a folder reference (see add_bundled_model.rb).
#
# The weights are ~1.8 GB and are NOT committed to git (GitHub's 100 MB/file limit).
# Run this once after cloning, before building for a device:
#     ./fetch_llm_weights.sh
#
# Idempotent: files already present with a nonzero size are skipped. curl resumes
# partial downloads (-C -). No Python / huggingface_hub dependency — plain curl.
#
# The revision is pinned to an exact commit for reproducibility — never track `main`.
# If you bump it, also re-verify the file list against the mlx-swift-examples pin
# (the local-folder loader requires config.json + tokenizer.json + tokenizer_config.json).
set -euo pipefail

REPO="mlx-community/Llama-3.2-3B-Instruct-4bit"
REVISION="7f0dc925e0d0afb0322d96f9255cfddf2ba5636e"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/Shared/Inference/llm/Model/Llama-3.2-3B-Instruct-4bit"

# config.json, tokenizer.json, tokenizer_config.json are required by the MLX local-folder
# load path; model.safetensors holds the weights; the last two are tiny and future-proof.
FILES=(
  config.json
  tokenizer.json
  tokenizer_config.json
  special_tokens_map.json
  model.safetensors.index.json
  model.safetensors
)

mkdir -p "$DIR"
echo "Fetching $REPO @ ${REVISION:0:12} → $DIR"

for f in "${FILES[@]}"; do
  dest="$DIR/$f"
  if [[ -s "$dest" ]]; then
    echo "  skip  $f (already present)"
    continue
  fi
  url="https://huggingface.co/$REPO/resolve/$REVISION/$f"
  echo "  get   $f"
  curl -fL --retry 3 -C - -o "$dest" "$url"
done

# Sanity checks: JSON parses, weights are the expected size.
python3 -c "import json,sys; json.load(open('$DIR/config.json'))" \
  || { echo "ERROR: config.json is not valid JSON" >&2; exit 1; }
size=$(wc -c < "$DIR/model.safetensors")
if (( size < 1500000000 )); then
  echo "ERROR: model.safetensors is only $size bytes (expected >1.5 GB)" >&2
  exit 1
fi

# Folder references copy verbatim — keep stray files out of the app bundle.
find "$DIR" -name '.DS_Store' -delete

echo "Done. $(du -sh "$DIR" | cut -f1) in $DIR"
